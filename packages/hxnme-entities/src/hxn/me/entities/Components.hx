package hxn.me.entities;

private typedef Declaration = {
	path:String,
	key:String,
	create:() -> Column,
	requires:() -> Array<Int>,
	facts:Array<String>
};

/**
	`Components` lists the component types of the program. Each has a number,
	from 0, which it gets before static initializers run and keeps. It also
	finds the component that a scene refers to by name.
**/
class Components {
	// Holds the component types by number. The column class of each one adds it here before static initializers run, so it has no initializer.
	static var declared:Null<Array<Declaration>>;

	/** The number of component types of the program. **/
	public static var count(get, never):Int;

	static inline function get_count():Int
		return all().length;

	/**
		Lists the component `path`, which scenes call `key`, and returns its
		number. `create` makes an empty column, and `requires` gives the
		numbers of the components that an entity gets with this one. `facts`
		holds the knowledge graph facts of its fields, each as `name:kind`.
		The column class of each component calls it once, before static
		initializers run.
	**/
	public static function declare(path:String, key:String, create:() -> Column, requires:() -> Array<Int>, facts:Array<String>):Int {
		if (declared == null)
			declared = [];
		return declared.push({
			path: path,
			key: key,
			create: create,
			requires: requires,
			facts: facts
		}) - 1;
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

	/** Returns the path of the component type `id`. **/
	public static inline function name(id:Int):String
		return all()[id].path;

	/** Returns an empty column for the component `id`. **/
	public static inline function column(id:Int):Column
		return all()[id].create();

	/** Returns the numbers of the components that an entity gets with the component `id`. **/
	public static inline function requires(id:Int):Array<Int>
		return all()[id].requires();

	/**
		Returns the number of the component that a scene calls `name`: its
		full path, such as `game.Position`, or the name in its `@:component`,
		which is the typedef's name unless `@:component` specifies another.
		It throws if no component has that name, or more than one.
	**/
	public static function find(name:String):Int {
		var declared = all();
		for (id in 0...declared.length)
			if (declared[id].path == name)
				return id;
		var found = [for (id in 0...declared.length) if (declared[id].key == name) id];
		if (found.length == 0)
			throw 'no component is called $name';
		if (found.length > 1) {
			var paths = [for (id in found) declared[id].path];
			paths.sort(Reflect.compare);
			throw '$name can be ${paths.join(" or ")}: write the full path';
		}
		return found[0];
	}

	/** Returns the name of the component `id` in scenes: its key, or its full path if another component has the same key. **/
	public static function sceneName(id:Int):String {
		var own = all()[id];
		for (d in all())
			if (d.key == own.key && d != own)
				return own.path;
		return own.key;
	}

	static function all():Array<Declaration>
		return declared == null ? [] : declared;
}
