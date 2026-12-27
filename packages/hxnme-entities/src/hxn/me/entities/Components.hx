package hxn.me.entities;

private typedef Declaration = {path:String, key:String, id:() -> Int, facts:Array<String>};

/**
	`Components` gives each component type a number, from 0, when the
	program first uses it, and creates its columns. It also finds the
	component that a scene refers to by name.
**/
class Components {
	static final names:Array<String> = [];
	static final keys:Array<String> = [];
	static final factories:Array<() -> Column> = [];
	static final requirers:Array<() -> Array<Int>> = [];
	static final required:Array<Null<Array<Int>>> = [];

	// The column class of each component adds it here before static initializers run, so it has no initializer.
	static var declared:Null<Array<Declaration>>;

	/** The number of component types that the program used so far. **/
	public static var count(get, never):Int;

	static inline function get_count():Int
		return names.length;

	/**
		Lists the component `path`, which scenes call `key`, with the
		knowledge graph facts of its fields, each as `name:kind`. The column
		class of each component calls it once.
	**/
	public static function declare(path:String, key:String, id:() -> Int, facts:Array<String>):Void {
		if (declared == null)
			declared = [];
		declared.push({path: path, key: key, id: id, facts: facts});
	}

	/**
		Returns the knowledge graph facts of every component of the program,
		each as `name:kind`, such as `Health_points:float`, in name order.
	**/
	public static function facts():Array<String> {
		var out = [for (d in all()) for (fact in d.facts) fact];
		out.sort(Reflect.compare);
		return out;
	}

	/** Gives the component `name` its number. Each generated column calls it once. **/
	public static function register(name:String, key:String, factory:() -> Column, requires:() -> Array<Int>):Int {
		names.push(name);
		keys.push(key);
		factories.push(factory);
		requirers.push(requires);
		required.push(null);
		return names.length - 1;
	}

	/** Returns the path of the component type `id`. **/
	public static inline function name(id:Int):String
		return names[id];

	/** Returns an empty column for the component `id`. **/
	public static inline function column(id:Int):Column
		return factories[id]();

	/** Returns the numbers of the components that an entity gets with the component `id`. **/
	public static function requires(id:Int):Array<Int> {
		var ids = required[id];
		if (ids == null) {
			ids = requirers[id]();
			required[id] = ids;
		}
		return ids;
	}

	/**
		Returns the number of the component that a scene calls `name`: its
		full path, such as `game.Position`, or the name in its `@:component`,
		which is the typedef's name unless `@:component` specifies another.
		It throws if no component has that name, or more than one.
	**/
	public static function find(name:String):Int {
		var found:Null<Declaration> = null;
		var others = [];
		for (d in all())
			if (d.path == name)
				return d.id();
		for (d in all())
			if (d.key == name) {
				if (found == null)
					found = d;
				else
					others.push(d.path);
			}
		if (found == null)
			throw 'no component is called $name';
		if (others.length > 0)
			throw '$name can be ${[found.path].concat(others).join(" or ")}: write the full path';
		return found.id();
	}

	/** Returns the name of the component `id` in scenes: its key, or its full path if another component has the same key. **/
	public static function sceneName(id:Int):String {
		var key = keys[id];
		for (d in all())
			if (d.key == key && d.path != names[id])
				return names[id];
		return key;
	}

	static function all():Array<Declaration>
		return declared == null ? [] : declared;
}
