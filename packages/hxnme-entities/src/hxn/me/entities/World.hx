package hxn.me.entities;

/**
	`World` holds the entities of an app and their components, as a
	resource. Each entity has a row in the table of its set of components.
	Systems change the world through `Commands`, and read it through
	`Query<...>`.
**/
class World {
	/** The number of entities that the world holds. **/
	public var count(default, null) = 0;

	/** The table of the entities without components. **/
	public final empty:Table;

	final generations:Array<Int> = [];
	final tableOf:Array<Null<Table>> = [];
	final rowOf:Array<Int> = [];
	// The free indices, oldest first from `freeHead`, so that an index waits as
	// long as it can before it is used again.
	final free:Array<Int> = [];
	var freeHead = 0;
	/** The tables of the world, in the order that they were made. Do not change the array. **/
	public final tables:Array<Table> = [];
	final byKey:Map<String, Table> = [];
	final queries:Array<QueryBase> = [];

	public function new() {
		empty = table([]);
	}

	/** Returns true if `entity` is in the world. **/
	public function alive(entity:Entity):Bool {
		var index = entity.index;
		return index < generations.length && generations[index] == entity.generation && tableOf[index] != null;
	}

	/** Returns the table of `entity`, or null if the entity is not in the world. **/
	public function tableOfEntity(entity:Entity):Null<Table>
		return alive(entity) ? tableOf[entity.index] : null;

	/** Returns the row of `entity` in its table. The entity must be in the world. **/
	public inline function rowOfEntity(entity:Entity):Int
		return rowOf[entity.index];

	/**
		Returns a new entity that is not in the world yet. `place` puts it in
		a table.
	**/
	public function reserve():Entity {
		var index;
		if (freeHead < free.length) {
			index = free[freeHead++];
			if (freeHead == free.length) {
				free.resize(0);
				freeHead = 0;
			}
		} else {
			index = generations.length;
			if (index > Entity.MAX_INDEX)
				throw 'the world holds ${Entity.MAX_INDEX + 1} entities, which is the most it can hold';
			generations.push(0);
			tableOf.push(null);
			rowOf.push(-1);
		}
		return Entity.make(index, generations[index]);
	}

	/**
		Puts the reserved `entity` in a new row of `table`, and returns the
		row. The caller adds the row to each column of the table.
	**/
	public function place(entity:Entity, table:Table):Int {
		var index = entity.index;
		var row = table.entities.length;
		table.entities.push(entity);
		tableOf[index] = table;
		rowOf[index] = row;
		count++;
		return row;
	}

	/**
		Gives `entity` the component `id`, with the values of `sourceRow` in
		`source`. If the entity has the component, its values change.
	**/
	public function add(entity:Entity, id:Int, source:Column, sourceRow:Int):Void {
		var index = entity.index;
		var from = tableOf[index];
		var row = rowOf[index];
		if (from.has(id)) {
			from.column(id).setFrom(source, sourceRow, row);
			return;
		}
		var to = from.with(this, id);
		move(entity, from, row, to);
		to.column(id).pushFrom(source, sourceRow);
	}

	/** Takes the component `id` from `entity`. It does nothing if the entity does not have it. **/
	public function remove(entity:Entity, id:Int):Void {
		var index = entity.index;
		var from = tableOf[index];
		if (!from.has(id))
			return;
		move(entity, from, rowOf[index], from.without(this, id));
	}

	/** Takes `entity` out of the world. **/
	public function despawn(entity:Entity):Void {
		var index = entity.index;
		var table = tableOf[index];
		if (table != null) {
			removeRow(table, rowOf[index]);
			count--;
		}
		tableOf[index] = null;
		generations[index] = (generations[index] + 1) & 1023;
		free.push(index);
	}

	/** Returns the entities of the world, table by table, in the order of their rows. **/
	public function entities():Array<Entity>
		return [for (table in tables) for (e in table.entities) e];

	/** Returns the table with the components `key`, in increasing order. **/
	public function table(key:Array<Int>):Table {
		var name = key.join(",");
		var table = byKey.get(name);
		if (table == null) {
			table = new Table(key);
			byKey.set(name, table);
			tables.push(table);
			for (query in queries)
				if (query.matches(table))
					query.tables.push(table);
		}
		return table;
	}

	/** Adds `query`, and gives it each table that it matches. Each query calls it once. **/
	public function register(query:QueryBase):Void {
		queries.push(query);
		for (table in tables)
			if (query.matches(table))
				query.tables.push(table);
	}

	// Copies the row of `entity` to `to`, for each component that `to` has, then
	// removes it from `from`.
	function move(entity:Entity, from:Table, row:Int, to:Table):Void {
		for (i in 0...from.key.length) {
			var id = from.key[i];
			if (to.has(id))
				to.column(id).pushFrom(from.columns[i], row);
		}
		removeRow(from, row);
		var index = entity.index;
		tableOf[index] = to;
		rowOf[index] = to.entities.length;
		to.entities.push(entity);
	}

	// Moves the last row of `table` into `row`.
	function removeRow(table:Table, row:Int):Void {
		for (column in table.columns)
			column.swapRemove(row);
		var entities = table.entities;
		var last = entities.length - 1;
		if (row != last) {
			var moved = entities[last];
			entities[row] = moved;
			rowOf[moved.index] = row;
		}
		entities.resize(last);
	}
}
