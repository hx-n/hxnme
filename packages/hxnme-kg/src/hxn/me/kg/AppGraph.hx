package hxn.me.kg;

import haxe.DynamicAccess;
import haxe.Json;
import hxn.Future;
import hxn.Unit;
import hxn.graphdb.KnowledgeBatch;
import hxn.graphdb.KnowledgeGraph;
import hxn.graphdb.KnowledgeQuery;
import hxn.graphdb.KnowledgeSchema;
import hxn.graphdb.KnowledgeSnapshot;
import hxn.me.Project;
import hxn.me.entities.Components;
import hxn.me.entities.Parent;
import hxn.me.entities.Query;
import hxn.me.entities.World;

/**
	`AppGraph` holds the knowledge graph of the app, in memory. Systems take
	it as a parameter.

	When the app starts, the graph receives the seed that the compiler wrote:
	the app's plugins, phases, systems, resources, components and queries.
	`capture` adds the entities of the world: one `Entity` node for each, with
	a `HAS` edge to each of its components, a `CHILD_OF` edge to its parent,
	and the facts of its components that have `@:knowledge`. Each capture
	replaces the one before, and the entities that it no longer finds are
	deleted. `query` runs Cypher after the work that started before it.

	Nodes are in the namespace that `kg.namespace` in hxnme.toml
	specifies, `hxnme` by default. `kg.interval` sets the seconds
	between captures that `KnowledgeGraphSystems` makes, and 0, the default,
	captures only when a system calls `capture`. Each capture copies every
	entity, so it allocates. Keep the interval long enough for the size of
	the world.
**/
// Under Emscripten, the heap has a fixed size unless the linker lets it grow, and the graph grows with the app.
#if cpp
@:buildXml('<linker id="exe" if="emscripten"><flag value="-sALLOW_MEMORY_GROWTH=1"/></linker>')
#end
@:hxnme.parameter
@:hxnme.reads("hxn.me.entities.World")
@:hxnme.graphSeed
class AppGraph {
	static inline final SOURCE = "app";

	/** The namespace of the app's nodes. **/
	public final namespace:String = Project.text("kg.namespace", "hxnme");

	/** The seconds between captures, or 0 to capture only when a system calls `capture`. **/
	public var interval:Float = Project.number("kg.interval", 0);

	/** The graph, after it opens. **/
	public var graph(default, null):Null<KnowledgeGraph>;

	final world:World;
	final parents:Query<Parent>;
	final entitySchema:KnowledgeSchema;
	// Holds the work in order: opening the graph, the seed, then each capture.
	var work:Future<Unit>;
	var revision = 0;
	var published:Map<String, Bool> = [];
	var last = 0.0;

	public function new(world:World) {
		this.world = world;
		parents = new Query<Parent>(world);
		entitySchema = {
			name: "Entity",
			version: 1,
			identity: "id",
			facts: [for (fact in Components.facts()) {
				var parts = fact.split(":");
				{name: parts[0], kind: parts[1], nullable: true};
			}],
			relations: [
				{name: "HAS", target: "Component", many: true, nullable: false},
				{name: "CHILD_OF", target: "Entity", many: false, nullable: true}
			],
			spatial: null
		};
		for (i in 0...entitySchema.facts.length)
			if (entitySchema.facts[i].name == "id" || (i > 0 && entitySchema.facts[i - 1].name == entitySchema.facts[i].name))
				throw 'two components of the app give an entity the fact `${entitySchema.facts[i].name}`, or one gives it `id`: give one another name with @:fact("name")';
		var seed = batches(seedSnapshots());
		work = KnowledgeGraph.open().flatMap(opened -> {
			graph = opened;
			return send(seed);
		});
	}

	/**
		Adds the entities of the world as they are now, and returns a future
		that completes when they are in the graph. The changes that a system's
		commands queue are not in the world until the system returns.
	**/
	public function capture():Future<Unit> {
		var snapshots = [];
		var found:Map<String, Bool> = [];
		for (table in world.tables) {
			var components = [for (id in table.key) Components.name(id)];
			for (row in 0...table.length) {
				var entity = table.entities[row];
				var id = entity.toString();
				var facts:DynamicAccess<Dynamic> = {};
				for (fact in entitySchema.facts)
					facts.set(fact.name, null);
				for (column in table.columns)
					column.facts(row, facts);
				var parent = parents.contains(entity) ? [parents.get(entity).parent.entity.toString()] : [];
				snapshots.push(new KnowledgeSnapshot(entitySchema, id, facts, [components, parent], null));
				found.set(id, true);
			}
		}
		var gone = [for (id in published.keys()) if (!found.exists(id)) id];
		gone.sort(Reflect.compare);
		for (id in gone)
			snapshots.push(new KnowledgeSnapshot(entitySchema, id, {}, [], null, null, true));
		published = found;
		var batches = batches(snapshots);
		return work = work.flatMap(_ -> send(batches));
	}

	/**
		Runs a Cypher query with named parameters, given as an object such as
		`{ns: graph.namespace}`, after the seed and every
		capture that started before it are in the graph.
	**/
	public function query(cypher:String, ?parameters:Dynamic):Future<KnowledgeQuery>
		return work.flatMap(_ -> graph.query(cypher, parameters));

	/** Captures the entities if `interval` seconds passed since the last capture, and the last capture is in the graph. **/
	public function tick(elapsed:Float):Void {
		if (interval > 0 && elapsed - last >= interval && work.isReady()) {
			last = elapsed;
			capture();
		}
	}

	// Closes the graph. Work that did not complete is lost, because the graph is in memory.
	@:allow(hxn.me.kg) function close():Void {
		if (graph == null)
			return;
		var closed = graph.close();
		graph = null;
		#if !(wasm || emscripten)
		// A browser cannot wait here, and closes the graph after the app returns to it.
		try
			closed.await()
		catch (error:haxe.Exception)
			hxn.Log.warn('the knowledge graph did not close: ${error.message}', "hxn.me.kg");
		#end
	}

	// Applies each batch in order. A batch that the graph rejects is logged, and the next one still applies.
	function send(batches:Array<KnowledgeBatch>):Future<Unit> {
		var done:Future<Unit> = Future.resolved(Unit.Nothing);
		for (batch in batches)
			done = done.flatMap(_ -> graph.apply(batch).recover(error -> {
				hxn.Log.warn('the knowledge graph rejects revision ${batch.revision}: ${error.message}', "hxn.me.kg");
				return Future.resolved(Unit.Nothing);
			}));
		return done;
	}

	// Groups snapshots into batches within the limits of hxn-graphdb: 256 snapshots and 1 MiB each.
	function batches(snapshots:Array<KnowledgeSnapshot>):Array<KnowledgeBatch> {
		var out = [];
		var i = 0;
		while (i < snapshots.length) {
			group(snapshots.slice(i, i + 256), out);
			i += 256;
		}
		return out;
	}

	function group(part:Array<KnowledgeSnapshot>, out:Array<KnowledgeBatch>) {
		try {
			out.push(new KnowledgeBatch(namespace, SOURCE, revision + 1, part));
			revision++;
		} catch (error:Dynamic) {
			if (part.length == 1 || Std.string(error).indexOf("1 MiB") < 0)
				throw error;
			var half = part.length >> 1;
			group(part.slice(0, half), out);
			group(part.slice(half), out);
		}
	}

	// Returns the nodes of the seed that the compiler wrote, as snapshots.
	static function seedSnapshots():Array<KnowledgeSnapshot> {
		var text = haxe.Resource.getString("hxnme.graph");
		if (text == null)
			return [];
		var snapshots = [];
		var batches:Array<Dynamic> = Json.parse(text);
		for (batch in batches) {
			var nodes:Array<Dynamic> = batch.nodes;
			for (node in nodes) {
				var links:Array<Array<String>> = [];
				for (row in (node.links : Array<Dynamic>))
					links.push([for (id in (row : Array<Dynamic>)) (id : String)]);
				snapshots.push(new KnowledgeSnapshot(schema(node.schema), node.id, node.facts, links, null));
			}
		}
		return snapshots;
	}

	// Copies a schema that haxe.Json parsed into typed arrays.
	static function schema(value:Dynamic):KnowledgeSchema {
		return {
			name: value.name,
			version: value.version,
			identity: value.identity,
			facts: [for (f in (value.facts : Array<Dynamic>)) {name: (f.name : String), kind: (f.kind : String), nullable: (f.nullable : Bool)}],
			relations: [
				for (r in (value.relations : Array<Dynamic>))
					{name: (r.name : String), target: (r.target : String), many: (r.many : Bool), nullable: (r.nullable : Bool)}
			],
			spatial: null
		};
	}
}
