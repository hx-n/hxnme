package hxn.me.entities;

import haxe.Exception;
import haxe.io.Bytes;
import hxn.Future;
import hxn.me.AssetContext;
import hxn.me.AssetType;

/**
	`Scene` holds entities and their components, read from JSON, for
	`Commands.spawnScene`. Each spawn makes new entities with copies of the
	scene's values. Scenes are assets: declare a field of type
	`AssetRef<Scene>`, and load it with `Assets`. A prefab is a scene with one
	root entity.

	```json
	{"entities": [
		{"id": "player", "components": {"Position": {"x": 0, "y": 0}}, "children": [
			{"components": {"Sprite": {"frame": 2}}}
		]},
		{"scene": "crate.json", "components": {"Position": {"x": 4, "y": 0}}}
	]}
	```

	The scene holds the values in columns of the same classes as the world,
	so a spawn copies rows without parsing anything.
**/
@:assetType(hxn.me.entities.Scene.type)
class Scene {
	/** Decodes scenes for `Assets`, and replaces their contents in place after the file changes. **/
	public static final type:AssetType<Scene> = new AssetType<Scene>("scene", decode, null, (scene, by) -> {
		scene.replaceWith(by);
		return true;
	});

	/** The file of the scene, for errors. **/
	public var source(default, null):String;

	/** The number of times that `replaceWith` gave the scene new contents. **/
	public var revision(default, null) = 0;

	/** The number of entities in the scene, with the entities of the scenes that it uses. **/
	public var count(get, never):Int;

	inline function get_count():Int
		return parents.length;

	// For each entity: the index of its parent in the scene or -1, the key that matches it across
	// revisions, and the range of its (component, row) pairs in `parts`. Parents come before their
	// children, and the first entity is a root.
	@:allow(hxn.me.entities) var parents:Array<Int> = [];
	@:allow(hxn.me.entities) var keys:Array<String> = [];
	@:allow(hxn.me.entities) var starts:Array<Int> = [0];
	@:allow(hxn.me.entities) var parts:Array<Int> = [];
	// The values of the scene, one column for each component number.
	@:allow(hxn.me.entities) var columns:Array<Null<Column>> = [];
	var tables:Array<Null<Table>> = [];
	var tablesOf:Null<World>;

	function new(source:String) {
		this.source = source;
	}

	/**
		Reads a scene from JSON `text`. `source` names the text in errors. It
		throws if the text is not a scene, or if an entity uses another scene:
		load such scenes with `Assets`.
	**/
	public static function read(text:String, source = "the scene"):Scene {
		var document = parse(text, source);
		return build(document, source, new Map());
	}

	/**
		Writes the entities of `world` as a scene in JSON: `roots` and their
		descendants, or else every entity. `Children` gives the order of the
		children. Entity fields that refer to entities outside the scene are
		written as null.
	**/
	public static function write(world:World, ?roots:Array<Entity>):String {
		var parentId = ColumnOf_Parent.componentId();
		var childrenId = ColumnOf_Children.componentId();
		if (roots == null)
			roots = [for (e in world.entities()) if (!world.tableOfEntity(e).has(parentId)) e];
		var order:Array<Entity> = [];
		var saved = new Map<Int, Bool>();
		function visit(e:Entity) {
			if (!world.alive(e) || saved.exists(cast e))
				return;
			saved.set(cast e, true);
			order.push(e);
			for (child in childrenOf(world, e, childrenId))
				visit(child);
		}
		for (root in roots)
			visit(root);
		var writer = new SceneWriter(saved);
		var texts = new Map<Int, String>();
		for (e in order) {
			var table = world.tableOfEntity(e);
			var row = world.rowOfEntity(e);
			var named = [];
			for (i in 0...table.key.length) {
				var id = table.key[i];
				if (id == parentId || id == childrenId)
					continue;
				writer.component = Components.name(id);
				table.columns[i].write(row, writer);
				named.push({name: Components.sceneName(id), text: writer.take()});
			}
			named.sort((a, b) -> Reflect.compare(a.name, b.name));
			texts.set(cast e, [for (n in named) SceneWriter.quoted(n.name) + ": " + n.text].join(", "));
		}
		var out = new StringBuf();
		function entity(e:Entity, indent:String, last:Bool) {
			out.add(indent + "{");
			var id = writer.idOf(e);
			var fields = [];
			if (id != null)
				fields.push('"id": ' + SceneWriter.quoted(id));
			fields.push('"components": {' + texts.get(cast e) + "}");
			out.add(fields.join(", "));
			var children = [for (c in childrenOf(world, e, childrenId)) if (texts.exists(cast c)) c];
			if (children.length > 0) {
				out.add(', "children": [\n');
				for (i in 0...children.length)
					entity(children[i], indent + "\t", i == children.length - 1);
				out.add(indent + "]");
			}
			out.add(last ? "}\n" : "},\n");
		}
		out.add('{"entities": [\n');
		var tops = [for (e in order) if (!hasSavedParent(world, e, saved, parentId)) e];
		for (i in 0...tops.length)
			entity(tops[i], "\t", i == tops.length - 1);
		out.add("]}\n");
		return out.toString();
	}

	/**
		Gives this scene the contents of `other`, and counts a revision.
		Entities that `spawnScene` made from it change to match when the
		app runs with scene reloading.
	**/
	public function replaceWith(other:Scene):Void {
		source = other.source;
		parents = other.parents;
		keys = other.keys;
		starts = other.starts;
		parts = other.parts;
		columns = other.columns;
		tables = [];
		tablesOf = null;
		revision++;
	}

	/** Returns the table of `world` for the components of the entity `index`. **/
	@:allow(hxn.me.entities) function table(index:Int, world:World):Table {
		if (tablesOf != world) {
			tables = [];
			tablesOf = world;
		}
		var table = tables[index];
		if (table == null) {
			table = world.empty;
			var p = starts[index];
			while (p < starts[index + 1]) {
				table = table.with(world, parts[p]);
				p += 2;
			}
			tables[index] = table;
		}
		return table;
	}

	static function childrenOf(world:World, e:Entity, childrenId:Int):Array<Entity> {
		var table = world.tableOfEntity(e);
		if (table == null || !table.has(childrenId))
			return [];
		var column:ColumnOf_Children = cast table.column(childrenId);
		return column.list[world.rowOfEntity(e)];
	}

	static function hasSavedParent(world:World, e:Entity, saved:Map<Int, Bool>, parentId:Int):Bool {
		var table = world.tableOfEntity(e);
		if (!table.has(parentId))
			return false;
		var column:ColumnOf_Parent = cast table.column(parentId);
		return saved.exists(cast column.entity[world.rowOfEntity(e)]);
	}

	static function decode(bytes:Bytes, context:AssetContext):Future<Scene> {
		var document = try parse(bytes.toString(), context.path) catch (e:Exception) return Future.rejected(e);
		var loaded = new Map<String, Scene>();
		var ready:Future<Bool> = Future.resolved(true);
		for (path in used(document)) {
			var file = context.resolve(path);
			ready = ready.flatMap(_ -> context.load(file, type).map(scene -> {
				loaded.set(path, scene);
				return true;
			}));
		}
		return ready.map(_ -> build(document, context.path, loaded));
	}

	static function parse(text:String, source:String):Dynamic {
		var document:Dynamic = try haxe.Json.parse(text) catch (e:Exception) throw new Exception('$source is not JSON: ${e.message}');
		if (!SceneReader.isObject(document) || !(Reflect.field(document, "entities") is Array))
			throw new Exception('$source is not a scene: a scene is an object with the array "entities"');
		for (field in Reflect.fields(document))
			if (field != "entities")
				throw new Exception('$source: a scene has no field $field');
		return document;
	}

	// Returns the paths of the scenes that the entities of `document` use, each once.
	static function used(document:Dynamic):Array<String> {
		var paths = [];
		function visit(entity:Dynamic) {
			if (!SceneReader.isObject(entity))
				return;
			var path:Dynamic = Reflect.field(entity, "scene");
			if (path is String && !paths.contains(path))
				paths.push(path);
			var children:Dynamic = Reflect.field(entity, "children");
			if (children is Array)
				for (child in (children : Array<Dynamic>))
					visit(child);
		}
		for (entity in (Reflect.field(document, "entities") : Array<Dynamic>))
			visit(entity);
		return paths;
	}

	static final ENTITY_FIELDS = ["id", "scene", "components", "children"];

	static function build(document:Dynamic, source:String, loaded:Map<String, Scene>):Scene {
		var scene = new Scene(source);
		var ids = new Map<String, Int>();
		var reader = new SceneReader(source, ids);
		var entities:Array<Dynamic> = Reflect.field(document, "entities");
		var parentId = ColumnOf_Parent.componentId();
		var childrenId = ColumnOf_Children.componentId();

		// The first pass checks each entity and gives it its index, so that fields can refer to later entities.
		var next = 0;
		var nth = 0;
		function index(entity:Dynamic) {
			nth++;
			reader.place = 'entity $nth';
			if (!SceneReader.isObject(entity))
				throw reader.fail("an entity is an object");
			for (field in Reflect.fields(entity))
				if (!ENTITY_FIELDS.contains(field))
					throw reader.fail('an entity has no field $field: its fields are ${ENTITY_FIELDS.join(", ")}');
			var id:Dynamic = Reflect.field(entity, "id");
			if (id != null) {
				if (!(id is String))
					throw reader.fail("the id of an entity is a string");
				if (ids.exists(id))
					throw reader.fail('two entities have the id "$id"');
				ids.set(id, next);
			}
			var path:Dynamic = Reflect.field(entity, "scene");
			if (path != null) {
				if (!(path is String))
					throw reader.fail("the scene of an entity is the path of a file");
				var used = loaded.get(path);
				if (used == null)
					throw reader.fail('the entity uses the scene $path: read a scene that uses other scenes as an asset');
				var roots = 0;
				for (p in used.parents)
					if (p < 0)
						roots++;
				if (roots != 1)
					throw reader.fail('the entity uses the scene $path, which has $roots root entities: a scene that an entity uses has one');
				next += used.count;
			} else
				next++;
			var components:Dynamic = Reflect.field(entity, "components");
			if (components != null && !SceneReader.isObject(components))
				throw reader.fail('"components" is an object, with the value of each component by its name');
			var children:Dynamic = Reflect.field(entity, "children");
			if (children != null && !(children is Array))
				throw reader.fail('"children" is an array of entities');
			if (children != null)
				for (child in (children : Array<Dynamic>))
					index(child);
		}
		for (entity in entities)
			index(entity);

		function column(id:Int):Column {
			while (scene.columns.length <= id)
				scene.columns.push(null);
			var c = scene.columns[id];
			if (c == null) {
				c = Components.column(id);
				scene.columns[id] = c;
			}
			return c;
		}
		// Adds the components that the components of the current entity require, from `first` in `parts`.
		function addRequired(first:Int) {
			var p = first;
			while (p < scene.parts.length) {
				for (required in Components.requires(scene.parts[p])) {
					var has = false;
					var q = first;
					while (q < scene.parts.length) {
						if (scene.parts[q] == required)
							has = true;
						q += 2;
					}
					if (!has) {
						var c = column(required);
						c.read({}, reader);
						scene.parts.push(required);
						scene.parts.push(c.length - 1);
					}
				}
				p += 2;
			}
		}

		// The second pass adds the entities in order: each one, the other entities of the scene that it
		// uses, then its children.
		nth = 0;
		function add(entity:Dynamic, parent:Int, parentKey:String) {
			nth++;
			var id:Dynamic = Reflect.field(entity, "id");
			reader.place = id != null ? 'the entity "$id"' : 'entity $nth';
			var self = scene.parents.length;
			var key = id != null ? (id : String) : parentKey + "/" + nth;
			var path:Dynamic = Reflect.field(entity, "scene");
			var used:Null<Scene> = path == null ? null : loaded.get(path);
			if (used != null) {
				var map = [for (i in 0...used.count) self + i];
				for (i in 0...used.count) {
					scene.parents.push(i == 0 ? parent : self + used.parents[i]);
					scene.keys.push(i == 0 ? key : key + "/" + used.keys[i]);
					var p = used.starts[i];
					while (p < used.starts[i + 1]) {
						var componentId = used.parts[p];
						var c = column(componentId);
						c.pushFrom(used.columns[componentId], used.parts[p + 1]);
						c.adopt(c.length - 1, map);
						scene.parts.push(componentId);
						scene.parts.push(c.length - 1);
						p += 2;
					}
					scene.starts.push(scene.parts.length);
				}
			} else {
				scene.parents.push(parent);
				scene.keys.push(key);
				scene.starts.push(scene.parts.length);
			}
			// The components of the entity follow the root's components in `parts`, and replace those of the same type.
			var components:Dynamic = Reflect.field(entity, "components");
			if (components != null) {
				var names = Reflect.fields(components);
				names.sort(Reflect.compare);
				var given = [];
				for (name in names) {
					var componentId = try Components.find(name) catch (e:Exception) throw reader.fail(e.message);
					if (componentId == parentId || componentId == childrenId)
						throw reader.fail('a scene gives no entity $name: an entity gets Parent and Children from "children"');
					var c = column(componentId);
					c.read(Reflect.field(components, name), reader);
					given.push(componentId);
					given.push(c.length - 1);
				}
				insert(scene, self, given);
			}
			if (used == null || components != null) {
				var rootStart = scene.starts[self];
				var rootEnd = scene.starts[self + 1];
				var extra = scene.parts.slice(rootEnd);
				scene.parts.resize(rootEnd);
				addRequired(rootStart);
				var added = scene.parts.slice(rootEnd);
				scene.parts.resize(rootEnd);
				for (v in extra)
					scene.parts.push(v);
				if (added.length > 0)
					insert(scene, self, added);
			}
			var children:Dynamic = Reflect.field(entity, "children");
			if (children != null)
				for (child in (children : Array<Dynamic>))
					add(child, self, key);
		}
		for (entity in entities)
			add(entity, -1, "");
		reader.place = "";
		return scene;
	}

	// Puts the (component, row) pairs `given` in the parts of the entity `index`. A pair replaces the
	// entity's pair of the same component, and the other pairs go after its last pair.
	static function insert(scene:Scene, index:Int, given:Array<Int>):Void {
		var start = scene.starts[index];
		var end = scene.starts[index + 1];
		var appended = [];
		var g = 0;
		while (g < given.length) {
			var replaced = false;
			var p = start;
			while (p < end) {
				if (scene.parts[p] == given[g]) {
					scene.parts[p + 1] = given[g + 1];
					replaced = true;
				}
				p += 2;
			}
			if (!replaced) {
				appended.push(given[g]);
				appended.push(given[g + 1]);
			}
			g += 2;
		}
		if (appended.length == 0)
			return;
		var after = scene.parts.splice(end, scene.parts.length - end);
		for (v in appended)
			scene.parts.push(v);
		for (v in after)
			scene.parts.push(v);
		for (i in (index + 1)...scene.starts.length)
			scene.starts[i] += appended.length;
	}
}

private typedef ColumnOf_Parent = ColumnOf<Parent>;
private typedef ColumnOf_Children = ColumnOf<Children>;
