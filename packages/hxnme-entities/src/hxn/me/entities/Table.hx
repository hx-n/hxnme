package hxn.me.entities;

/**
	`Table` holds the entities that have the same set of components, one row
	for each entity, and one column for each component.
**/
class Table {
	/** The component numbers of the table, in increasing order. **/
	public final key:Array<Int>;

	/** The columns, in the order of `key`. **/
	public final columns:Array<Column>;

	/** The entity of each row. **/
	public final entities:Array<Entity> = [];

	// The index in `columns` of each component number, or -1.
	final columnOf:Array<Int>;
	final added:Map<Int, Table> = [];
	final removed:Map<Int, Table> = [];

	public function new(key:Array<Int>) {
		this.key = key;
		columns = [for (id in key) Components.column(id)];
		columnOf = [for (_ in 0...Components.count) -1];
		for (i in 0...key.length)
			columnOf[key[i]] = i;
	}

	/** The number of rows. **/
	public var length(get, never):Int;

	inline function get_length():Int
		return entities.length;

	/** Returns true if the table has the component `id`. **/
	public inline function has(id:Int):Bool
		return id < columnOf.length && columnOf[id] >= 0;

	/** Returns the column of the component `id`. The table must have it. **/
	public inline function column(id:Int):Column
		return columns[columnOf[id]];

	/** Returns the table that has the components of this one and `id`. **/
	public function with(world:World, id:Int):Table {
		var table = added.get(id);
		if (table == null) {
			var next = key.copy();
			next.push(id);
			next.sort((a, b) -> a - b);
			table = world.table(next);
			added.set(id, table);
		}
		return table;
	}

	/** Returns the table that has the components of this one except `id`. **/
	public function without(world:World, id:Int):Table {
		var table = removed.get(id);
		if (table == null) {
			table = world.table(key.filter(other -> other != id));
			removed.set(id, table);
		}
		return table;
	}
}
