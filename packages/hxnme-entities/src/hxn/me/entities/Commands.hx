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
**/
@:hxnme.parameter
@:hxnme.writes("hxn.me.entities.World")
class Commands {
	static inline final SPAWN = 0;
	static inline final ADD = 1;
	static inline final REMOVE = 2;
	static inline final DESPAWN = 3;

	/** The world that the commands change. **/
	public final world:World;

	// The values of the added components, one column for each component number.
	final staging:Array<Null<Column>> = [];
	final ops:Array<Int> = [];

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

	/** Despawns `entity`. **/
	public function despawn(entity:Entity):Void {
		ops.push(DESPAWN);
		ops.push(cast entity);
	}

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

	@:noCompletion public function removeId(entity:Entity, id:Int):Void {
		ops.push(REMOVE);
		ops.push(cast entity);
		ops.push(id);
	}

	/**
		Applies the commands in order. The schedule calls it after each system
		that takes `Commands`. Commands for an entity that is no longer in
		the world do nothing.
	**/
	@:hxnme.afterSystem
	public function apply():Void {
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
				case REMOVE:
					if (world.alive(entity))
						world.remove(entity, ops[i + 2]);
					i += 3;
				case _:
					if (world.alive(entity))
						world.despawn(entity);
					i += 2;
			}
		}
		ops.resize(0);
		for (column in staging)
			if (column != null)
				column.clear();
	}
}
