package hxn.me.macro;

#if macro
import haxe.DynamicAccess;
import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import sys.FileSystem;
import sys.io.File;

/** One fact of a graph schema: a property of each node. **/
typedef GraphFact = {
	var name:String;

	/** `string`, `int`, `float`, `bool`, or one of them followed by `[]`. **/
	var kind:String;

	var nullable:Bool;
}

/** One relation of a graph schema: the edges from each node to nodes of `target`. **/
typedef GraphRelation = {
	var name:String;
	var target:String;
	var many:Bool;
	var nullable:Bool;
}

typedef GraphSchema = {
	var name:String;
	var facts:Array<GraphFact>;
	var relations:Array<GraphRelation>;
}

typedef GraphNode = {
	var schema:String;
	var id:String;
	var facts:DynamicAccess<Dynamic>;

	/** The ids of the targets of each relation, by relation name. **/
	var links:DynamicAccess<Array<String>>;
}

/** The schemas and nodes that one generated type adds to the seed. **/
typedef GraphPart = {
	var schemas:Array<GraphSchema>;
	var nodes:Array<GraphNode>;
}

/**
	`Graph` writes the knowledge graph seed of an app: a description of its
	plugins, phases, systems and resources, and of what plugins add, such as
	the components and queries of hxnme-entities. The seed is a JSON array of
	knowledge batches in the hxn-graphdb format, so `KnowledgeGraph` loads it,
	and gameplay code and AI agents query it with Cypher.

	Each generated type that adds to the seed carries `@:hxnme.graph` with
	the JSON of a `GraphPart`. After typing, `write` reads the parts from the
	types of the program, so a type that the compilation server keeps from an
	earlier compile still adds its part. The file goes next to the compiled
	program as `hxnme-graph.json`, or to the path of `-D hxnme_graph`. If a
	class of the program has `@:hxnme.graphSeed`, the seed is also the
	resource `hxnme.graph`, which that class reads at run time. The schedule
	never reads the seed.
**/
class Graph {
	public static inline final META = ":hxnme.graph";

	/**
		On a system parameter type, `@:hxnme.graphEdge(relation, target, id)`
		gives each system that takes the parameter an edge `relation` to the
		node `id` of the schema `target`. The names that such a parameter reads
		and writes are not resources of the systems: its node describes them.
	**/
	public static inline final EDGE = ":hxnme.graphEdge";

	public static inline final SEED = ":hxnme.graphSeed";
	public static inline final RESOURCE = "hxnme.graph";
	public static inline final NAMESPACE = "hxnme";
	public static inline final SOURCE = "compiler";

	// Nodes of these schemas come first, so that the targets of relations come before the nodes
	// that refer to them. The schemas of plugins follow, in name order.
	static final ORDER = ["Phase", "Resource", "Component", "Query", "System", "Plugin"];

	static final lines:Map<String, Array<Int>> = [];

	/** Returns the metadata that adds `part` to the seed. **/
	public static function entry(part:GraphPart, pos:Position):MetadataEntry
		return {name: META, params: [macro $v{Json.stringify(part)}], pos: pos};

	/** Returns a fact of a schema. **/
	public static function fact(name:String, kind:String, nullable = false):GraphFact
		return {name: name, kind: kind, nullable: nullable};

	/** Returns a relation of a schema. **/
	public static function relation(name:String, target:String, many = true, nullable = false):GraphRelation
		return {name: name, target: target, many: many, nullable: nullable};

	/**
		Returns the file and line of `pos`. The file is relative to the
		directory of the app's `hxnme.toml`, or of the working directory
		without one, when it is in that directory, and absolute otherwise.
	**/
	public static function place(pos:Position):{file:String, line:Int} {
		var infos = Context.getPosInfos(pos);
		var file = infos.file;
		if (file == null || file == "" || !FileSystem.exists(file))
			return {file: file, line: 1};
		var full = Path.normalize(FileSystem.absolutePath(file));
		var starts = lines.get(full);
		if (starts == null) {
			starts = [0];
			var text = File.getBytes(full);
			for (i in 0...text.length)
				if (text.get(i) == "\n".code)
					starts.push(i + 1);
			lines.set(full, starts);
		}
		// The line is the number of line starts at or before the position.
		var low = 0, high = starts.length;
		while (low < high) {
			var middle = (low + high) >> 1;
			if (starts[middle] <= infos.min)
				low = middle + 1;
			else
				high = middle;
		}
		return {file: relative(full), line: low};
	}

	/** Returns `file` relative to the app's directory when it is in that directory. **/
	public static function relative(file:String):String {
		var full = Path.normalize(FileSystem.absolutePath(file));
		var base = Path.addTrailingSlash(Path.normalize(FileSystem.absolutePath(directory())));
		return StringTools.startsWith(full, base) ? full.substr(base.length) : full;
	}

	static function directory():String {
		var project = Context.definedValue("hxnme_project");
		return project != null && project != "" ? Path.directory(project) : Sys.getCwd();
	}

	/** Writes the seed of the program whose types are `types`. **/
	public static function write(types:Array<Type>):Void {
		// A CPPIA host compiles only part of the program, and its resource would hide the script's.
		if (Context.defined("display") || Context.defined("dll_export"))
			return;
		var schemas = new Map<String, GraphSchema>();
		var texts = new Map<String, String>();
		var nodes = new Map<String, GraphNode>();
		var keys = [];
		var seed = false;
		for (t in types) {
			var meta = switch t {
				case TInst(c, _): c.get().meta;
				case TAbstract(a, _): a.get().meta;
				case _: continue;
			}
			if (meta.has(SEED))
				seed = true;
			for (entry in meta.extract(META)) {
				var part:GraphPart = Json.parse(switch entry.params[0].expr {
					case EConst(CString(text)): text;
					case _: continue;
				});
				for (schema in part.schemas) {
					var text = Json.stringify(schema);
					var known = texts.get(schema.name);
					if (known != null && known != text)
						Context.error('the app declares the graph schema `${schema.name}` in two ways', entry.pos);
					texts.set(schema.name, text);
					schemas.set(schema.name, schema);
				}
				for (node in part.nodes) {
					var key = node.schema + "\x00" + node.id;
					var known = nodes.get(key);
					if (known != null) {
						if (Json.stringify(known) != Json.stringify(node))
							Context.error('the app describes the graph node `${node.id}` of `${node.schema}` in two ways', entry.pos);
						continue;
					}
					nodes.set(key, node);
					keys.push(key);
				}
			}
		}
		if (keys.length == 0)
			return;
		var ordered = [for (key in keys) nodes.get(key)];
		ordered.sort((a, b) -> {
			var ra = rank(a.schema), rb = rank(b.schema);
			if (ra != rb)
				return ra - rb;
			if (a.schema != b.schema)
				return a.schema < b.schema ? -1 : 1;
			return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
		});
		var encoded = [for (node in ordered) encode(node, schemas)];
		var text = batches(encoded);
		if (seed)
			Context.addResource(RESOURCE, Bytes.ofString(text));
		var out = Context.definedValue("hxnme_graph");
		if (out == null || out == "" || out == "1") {
			var program = Compiler.getOutput();
			if (program == null || program == "")
				return;
			var dir = Path.extension(program) == "" || FileSystem.isDirectory(program) ? program : Path.directory(program);
			out = Path.join([dir == "" ? "." : dir, "hxnme-graph.json"]);
		}
		var dir = Path.directory(out);
		if (dir != "" && !FileSystem.exists(dir))
			FileSystem.createDirectory(dir);
		if (!FileSystem.exists(out) || File.getContent(out) != text)
			File.saveContent(out, text);
	}

	static function rank(schema:String):Int {
		var index = ORDER.indexOf(schema);
		return index < 0 ? ORDER.length : index;
	}

	// Returns the JSON of `node` in the order of keys that hxn-graphdb writes.
	static function encode(node:GraphNode, schemas:Map<String, GraphSchema>):String {
		var schema = schemas.get(node.schema);
		var pos = Context.currentPos();
		if (schema == null)
			Context.error('the graph node `${node.id}` has the schema `${node.schema}`, which the app does not declare', pos);
		var facts = [];
		for (f in schema.facts) {
			var value:Dynamic = node.facts.get(f.name);
			if (value == null && !f.nullable)
				Context.error('the graph node `${node.id}` of `${schema.name}` has no `${f.name}`', pos);
			facts.push(quote(f.name) + ":" + Json.stringify(value));
		}
		var links = [];
		for (r in schema.relations) {
			var ids = node.links.get(r.name);
			ids = ids == null ? [] : ids.copy();
			ids.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
			var unique = [];
			for (id in ids)
				if (unique.length == 0 || unique[unique.length - 1] != id)
					unique.push(id);
			if ((!r.many && unique.length > 1) || (!r.many && !r.nullable && unique.length != 1))
				Context.error('the graph node `${node.id}` of `${schema.name}` needs one `${r.name}`', pos);
			links.push(Json.stringify(unique));
		}
		var schemaFacts = [
			for (f in schema.facts)
				'{"name":${quote(f.name)},"kind":${quote(f.kind)},"nullable":${f.nullable}}'
		];
		var relations = [
			for (r in schema.relations)
				'{"name":${quote(r.name)},"target":${quote(r.target)},"many":${r.many},"nullable":${r.nullable}}'
		];
		var schemaText = '{"name":${quote(schema.name)},"version":1,"identity":"id","facts":[${schemaFacts.join(",")}],"relations":[${relations.join(",")}],"spatial":null}';
		return '{"schema":$schemaText,"id":${quote(node.id)},"facts":{${facts.join(",")}},"links":[${links.join(",")}],"bounds":null,"asset":null,"deleted":false}';
	}

	// Returns the seed as batches within the limits of hxn-graphdb: 256 nodes and 1 MiB each.
	static function batches(nodes:Array<String>):String {
		var out = [];
		var current = [];
		var size = 0;
		function flush() {
			if (current.length == 0)
				return;
			var header = '{"version":1,"namespace":"$NAMESPACE","source":"$SOURCE","revision":${out.length + 1},"nodes":[\n';
			out.push(header + current.join(",\n") + "\n]}");
			current = [];
			size = 0;
		}
		for (node in nodes) {
			var length = Bytes.ofString(node).length + 2;
			if (current.length == 256 || size + length > 1000000)
				flush();
			current.push(node);
			size += length;
		}
		flush();
		return "[\n" + out.join(",\n") + "\n]\n";
	}

	static function quote(text:String):String
		return Json.stringify(text);
}
#end
