package hxn.me.entities;

/**
	`Entity` identifies one entity of a `World`. The low 22 bits hold its
	index, and the high 10 bits hold its generation. When an entity is
	despawned, its index can identify a new entity, with the next
	generation, so the old `Entity` no longer refers to anything.
**/
abstract Entity(Int) {
	/** The value that refers to no entity. **/
	public static inline final NONE:Entity = new Entity(-1);

	static inline final INDEX_BITS = 22;

	/** The largest number of entities that a world holds at one time. **/
	public static inline final MAX_INDEX = (1 << INDEX_BITS) - 1;

	inline function new(value:Int)
		this = value;

	/** Returns the entity with `index` and `generation`. **/
	public static inline function make(index:Int, generation:Int):Entity
		return new Entity(index | (generation << INDEX_BITS));

	/** The index of the entity in its world. **/
	public var index(get, never):Int;

	inline function get_index():Int
		return this & MAX_INDEX;

	/** The generation of the index, from 0 to 1023. **/
	public var generation(get, never):Int;

	inline function get_generation():Int
		return this >>> INDEX_BITS;

	/** Returns `index:generation`, such as `12:0`. **/
	public function toString():String
		return this == -1 ? "none" : '$index:$generation';
}
