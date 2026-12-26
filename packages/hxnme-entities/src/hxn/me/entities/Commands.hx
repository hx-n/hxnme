package hxn.me.entities;

#if macro
import haxe.macro.Expr;
#end

/**
	`Commands` spawns and despawns entities, and adds and removes their
	components. Systems take it as a parameter. The changes apply in
	order after the system returns, so the system's queries do not change
	while it runs.

	```haxe
	var e = commands.spawn(Position({x: 0, y: 0}), Velocity({x: 1, y: 0}), Frozen);
	commands.add(e, Health({points: 3}));
	commands.remove(e, Velocity);
	commands.despawn(e);
	```

	Write a component without fields as its type alone, such as `Frozen`.
	`spawnScene` spawns the entities of a `Scene`.
**/
@:hxnme.parameter
@:hxnme.writes("hxn.me.entities.World")
class Commands {
	static inline final SPAWN = 0;
	static inline final ADD = 1;
	static inline final REMOVE = 2;
	static inline final DESPAWN = 3;
	static inline final ADD_MISSING = 4;
	static inline final SET_PARENT = 5;
	static inline final REMOVE_PARENT = 6;
	static inline final DESPAWN_TREE = 7;
	static inline final SPAWN_SCENE = 8;
	static inline final REFRESH_SCENES = 9;

	/** The world that the commands change. **/
	public final world:World;

	// The values of the added components, one column for each component number.
	final staging:Array<Null<Column>> = [];
	final ops:Array<Int> = [];
	#if !macro
	var hierarchy:Null<Hierarchy>;
	// The scenes of the queued spawns, and the entities of the scene that `apply` spawns.
	final scenes:Array<Scene> = [];
	final map:Array<Int> = [];
	#if (hxnme_dev || hxnme_scene_reload)
	final instances:Array<SceneInstance> = [];
	#end
	#end

	public function new(world:World) {
		this.world = world;
	}

	/**
		Spawns an entity with `components`, and returns it. The entity is in
		the world after the system returns.
	**/
	public macro function spawn(self:Expr, components:Array<Expr>):ExprOf<Entity>
		return hxn.me.entities.macro.CommandMacros.spawn(self, components);

	/** Gives `entity` a component, such as `Health({points: 3})`. If the entity has it, its values change. **/
	public macro function add(self:Expr, entity:ExprOf<Entity>, component:Expr):Expr
		return hxn.me.entities.macro.CommandMacros.add(self, entity, component);

	/** Takes the component type `component` from `entity`. **/
	public macro function remove(self:Expr, entity:ExprOf<Entity>, component:Expr):Expr
		return hxn.me.entities.macro.CommandMacros.remove(self, entity, component);

	/** Despawns `entity`. Each of its children loses its parent, and becomes a root. **/
	public function despawn(entity:Entity):Void {
		ops.push(DESPAWN);
		ops.push(cast entity);
	}

	/** Despawns `entity` and its descendants. **/
	public function despawnTree(entity:Entity):Void {
		ops.push(DESPAWN_TREE);
		ops.push(cast entity);
	}

	/**
		Makes `parent` the parent of `child`, and adds `child` at the end of
		the `Children` of `parent`. If `child` had a parent, it leaves that
		parent's children. Applying it throws if `child` is `parent` or one
		of its ancestors.
	**/
	public function setParent(child:Entity, parent:Entity):Void {
		ops.push(SET_PARENT);
		ops.push(cast child);
		ops.push(cast parent);
	}

	/** Takes the parent from `child`, so that it becomes a root. **/
	public function removeParent(child:Entity):Void {
		ops.push(REMOVE_PARENT);
		ops.push(cast child);
	}

	#if !macro
	/**
		Spawns the entities of `scene`, and returns its first root entity.
		The entities are in the world after the system returns. To give the
		root a parent, call `setParent` after this.
	**/
	public function spawnScene(scene:Scene):Entity {
		var n = scene.count;
		if (n == 0)
			return Entity.NONE;
		ops.push(SPAWN_SCENE);
		ops.push(scenes.length);
		ops.push(n);
		scenes.push(scene);
		var first = Entity.NONE;
		for (i in 0...n) {
			var e = world.reserve();
			ops.push(cast e);
			if (i == 0)
				first = e;
		}
		return first;
	}

	/**
		Changes the entities that `spawnScene` made from each scene with a
		new revision to match the scene. `SceneSystems` calls it each frame.
		It does nothing unless the app runs under `hxn me dev` or with
		`-D hxnme_scene_reload`.
	**/
	public function refreshScenes():Void {
		#if (hxnme_dev || hxnme_scene_reload)
		var i = 0;
		while (i < instances.length) {
			var instance = instances[i];
			if (!world.alive(cast instance.entities[0])) {
				instances.splice(i, 1);
				continue;
			}
			if (instance.revision != instance.scene.revision) {
				ops.push(REFRESH_SCENES);
				ops.push(0);
				return;
			}
			i++;
		}
		#end
	}
	#end

	/** Returns the column that holds the values of the added components `id`. **/
	@:noCompletion public function stage(id:Int):Column {
		while (staging.length <= id)
			staging.push(null);
		var column = staging[id];
		if (column == null) {
			column = Components.column(id);
			staging[id] = column;
		}
		return column;
	}

	@:noCompletion public function beginSpawn(count:Int):Entity {
		var entity = world.reserve();
		ops.push(SPAWN);
		ops.push(cast entity);
		ops.push(count);
		return entity;
	}

	@:noCompletion public inline function part(id:Int, row:Int):Void {
		ops.push(id);
		ops.push(row);
	}

	@:noCompletion public function addStaged(entity:Entity, id:Int, row:Int):Void {
		ops.push(ADD);
		ops.push(cast entity);
		ops.push(id);
		ops.push(row);
	}

	@:noCompletion public function addMissing(entity:Entity, id:Int, row:Int):Void {
		ops.push(ADD_MISSING);
		ops.push(cast entity);
		ops.push(id);
		ops.push(row);
	}

	@:noCompletion public function removeId(entity:Entity, id:Int):Void {
		ops.push(REMOVE);
		ops.push(cast entity);
		ops.push(id);
	}

	#if !macro
	// No entity has a parent until the first setParent, so the hierarchy starts then.
	function links():Hierarchy {
		if (hierarchy == null)
			hierarchy = new Hierarchy(world);
		return hierarchy;
	}

	/**
		Applies the commands in order. The schedule calls it after each system
		that takes `Commands`. Commands for an entity that is no longer in
		the world do nothing.
	**/
	@:hxnme.afterSystem
	public function apply():Void {
		try {
			run();
		} catch (e:haxe.Exception) {
			reset();
			throw e;
		}
		reset();
	}

	function run():Void {
		var i = 0;
		while (i < ops.length) {
			var entity:Entity = cast ops[i + 1];
			switch ops[i] {
				case SPAWN:
					var n = ops[i + 2];
					var table = world.empty;
					for (k in 0...n)
						table = table.with(world, ops[i + 3 + 2 * k]);
					world.place(entity, table);
					for (k in 0...n) {
						var id = ops[i + 3 + 2 * k];
						table.column(id).pushFrom(staging[id], ops[i + 4 + 2 * k]);
					}
					i += 3 + 2 * n;
				case ADD:
					if (world.alive(entity))
						world.add(entity, ops[i + 2], staging[ops[i + 2]], ops[i + 3]);
					i += 4;
				case ADD_MISSING:
					var table = world.tableOfEntity(entity);
					if (table != null && !table.has(ops[i + 2]))
						world.add(entity, ops[i + 2], staging[ops[i + 2]], ops[i + 3]);
					i += 4;
				case REMOVE:
					if (world.alive(entity))
						world.remove(entity, ops[i + 2]);
					i += 3;
				case SET_PARENT:
					links().setParent(entity, cast ops[i + 2]);
					i += 3;
				case REMOVE_PARENT:
					links().removeParent(entity);
					i += 2;
				case DESPAWN_TREE:
					links().despawn(entity, true);
					i += 2;
				case SPAWN_SCENE:
					var scene = scenes[ops[i + 1]];
					var n = ops[i + 2];
					map.resize(0);
					for (k in 0...n)
						map.push(ops[i + 3 + k]);
					spawnRows(scene);
					#if (hxnme_dev || hxnme_scene_reload)
					instances.push(new SceneInstance(scene, map.copy()));
					#end
					i += 3 + n;
				case REFRESH_SCENES:
					#if (hxnme_dev || hxnme_scene_reload)
					for (instance in instances)
						if (instance.revision != instance.scene.revision && world.alive(cast instance.entities[0]))
							refresh(instance);
					#end
					i += 2;
				case _:
					if (hierarchy != null)
						hierarchy.despawn(entity, false);
					else if (world.alive(entity))
						world.despawn(entity);
					i += 2;
			}
		}
	}

	// Places the entities of `scene`, which `map` gives, with copies of its values, and gives them their parents.
	function spawnRows(scene:Scene):Void {
		for (k in 0...scene.count) {
			var e:Entity = cast map[k];
			var table = scene.table(k, world);
			world.place(e, table);
			var p = scene.starts[k];
			while (p < scene.starts[k + 1]) {
				var id = scene.parts[p];
				var column = table.column(id);
				column.pushFrom(scene.columns[id], scene.parts[p + 1]);
				column.adopt(column.length - 1, map);
				p += 2;
			}
		}
		for (k in 0...scene.count)
			if (scene.parents[k] >= 0)
				links().setParent(cast map[k], cast map[scene.parents[k]]);
	}

	#if (hxnme_dev || hxnme_scene_reload)
	// Changes the entities of `instance` to match the new revision of its scene. An entity keeps its
	// place if the scene still has its key. The values that the scene gives replace the entity's, the
	// components that the old revision gave and the new one does not are removed, and components that
	// systems added stay.
	function refresh(instance:SceneInstance):Void {
		var scene = instance.scene;
		var byKey = new Map<String, Int>();
		for (k in 0...instance.keys.length)
			if (world.alive(cast instance.entities[k]))
				byKey.set(instance.keys[k], k);
		var old:Array<Int> = [];
		map.resize(0);
		for (k in 0...scene.count) {
			var o = byKey.get(scene.keys[k]);
			if (o != null) {
				byKey.remove(scene.keys[k]);
				old.push(o);
				map.push(instance.entities[o]);
			} else {
				var e = world.reserve();
				world.place(e, world.empty);
				old.push(-1);
				map.push(cast e);
			}
		}
		var tree = links();
		for (o in byKey)
			tree.despawn(cast instance.entities[o], false);
		// Entities whose parent in the scene changes leave their parent first, so that no step makes a cycle.
		for (k in 0...scene.count) {
			var o = old[k];
			if (o < 0 || instance.parents[o] < 0)
				continue;
			var was:Entity = cast instance.entities[instance.parents[o]];
			var now:Entity = scene.parents[k] < 0 ? Entity.NONE : cast map[scene.parents[k]];
			if (was != now)
				tree.removeParent(cast map[k]);
		}
		for (k in 0...scene.count) {
			var e:Entity = cast map[k];
			var o = old[k];
			if (o >= 0) {
				var p = instance.starts[o];
				while (p < instance.starts[o + 1]) {
					var id = instance.parts[p];
					if (!gives(scene, k, id))
						world.remove(e, id);
					p += 2;
				}
			}
			var p = scene.starts[k];
			while (p < scene.starts[k + 1]) {
				var id = scene.parts[p];
				world.add(e, id, scene.columns[id], scene.parts[p + 1]);
				world.tableOfEntity(e).column(id).adopt(world.rowOfEntity(e), map);
				p += 2;
			}
		}
		for (k in 0...scene.count)
			if (scene.parents[k] >= 0 && tree.parentOf(cast map[k]) != cast map[scene.parents[k]])
				tree.setParent(cast map[k], cast map[scene.parents[k]]);
		instance.update(map.copy());
	}

	static function gives(scene:Scene, index:Int, id:Int):Bool {
		var p = scene.starts[index];
		while (p < scene.starts[index + 1]) {
			if (scene.parts[p] == id)
				return true;
			p += 2;
		}
		return false;
	}
	#end

	// Drops the commands and their staged values.
	function reset():Void {
		ops.resize(0);
		scenes.resize(0);
		for (column in staging)
			if (column != null)
				column.clear();
	}
	#end
}
