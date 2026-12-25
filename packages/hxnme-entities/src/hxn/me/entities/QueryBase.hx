package hxn.me.entities;

/**
	`QueryBase` holds the tables that a query matches. Each `Query<...>`
	type extends it. The world gives a query each new table that it matches.
**/
class QueryBase {
	/** The world of the query. **/
	public final world:World;

	/** The tables that the query matches. **/
	public final tables:Array<Table> = [];

	final required:Array<Int>;
	final excluded:Array<Int>;

	function new(world:World, required:Array<Int>, excluded:Array<Int>) {
		this.world = world;
		this.required = required;
		this.excluded = excluded;
		world.register(this);
	}

	/** Returns true if the query matches the entities of `table`. **/
	public function matches(table:Table):Bool {
		for (id in required)
			if (!table.has(id))
				return false;
		for (id in excluded)
			if (table.has(id))
				return false;
		return true;
	}

	/** Returns true if the query matches `entity`. **/
	public function contains(entity:Entity):Bool {
		var table = world.tableOfEntity(entity);
		return table != null && matches(table);
	}

	/** Returns the number of entities that the query matches. **/
	public function count():Int {
		var n = 0;
		for (table in tables)
			n += table.entities.length;
		return n;
	}
}
