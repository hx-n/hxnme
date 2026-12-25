package hxn.me.entities;

/**
	`Components` gives each component type a number, from 0, when the
	program first uses it, and creates its columns.
**/
class Components {
	static final names:Array<String> = [];
	static final factories:Array<() -> Column> = [];

	/** The number of component types that the program used so far. **/
	public static var count(get, never):Int;

	static inline function get_count():Int
		return names.length;

	/** Gives the component `name` its number. Each generated column calls it once. **/
	public static function register(name:String, factory:() -> Column):Int {
		names.push(name);
		factories.push(factory);
		return names.length - 1;
	}

	/** Returns the path of the component type `id`. **/
	public static inline function name(id:Int):String
		return names[id];

	/** Returns an empty column for the component `id`. **/
	public static inline function column(id:Int):Column
		return factories[id]();
}
