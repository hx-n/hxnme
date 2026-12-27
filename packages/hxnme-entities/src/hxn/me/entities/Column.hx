package hxn.me.entities;

/**
	`Column` stores one component for the rows of a table. Each field of
	the component has an hxn typed buffer, such as `hxn.Float32Buffer`, or
	an array for a field that holds references. hxnme generates a subclass
	of it for each component type.
**/
abstract class Column {
	/** The number of rows. The buffers can have room for more. **/
	public var length(default, null) = 0;

	public function new() {}

	/** Adds a row with the values of `row` in `source`, a column of the same component. **/
	public abstract function pushFrom(source:Column, row:Int):Void;

	/** Sets `row` to the values of `sourceRow` in `source`, a column of the same component. **/
	public abstract function setFrom(source:Column, sourceRow:Int, row:Int):Void;

	/** Moves the last row into `row`, and removes the last row. **/
	public abstract function swapRemove(row:Int):Void;

	/** Removes every row. **/
	public abstract function clear():Void;

	/**
		Adds a row with the values of `value`, an object that `haxe.Json`
		parsed from a scene. Fields that the value leaves out get their
		defaults. It throws through `reader` if the value does not fit the
		component.
	**/
	public abstract function read(value:Dynamic, reader:SceneReader):Void;

	/** Writes the values of `row` as a JSON object to `writer`. **/
	public abstract function write(row:Int, writer:SceneWriter):Void;

	/**
		Makes the values of `row`, copied from a scene, the row's own: each
		array field gets a copy of its array, and each entity field the entity
		that `map` gives for its index in the scene.
	**/
	public abstract function adopt(row:Int, map:Array<Int>):Void;

	/**
		Sets in `out` the knowledge graph facts of `row`: the fields with
		`@:fact` of a component with `@:knowledge`. Other components set none.
	**/
	public function facts(row:Int, out:haxe.DynamicAccess<Dynamic>):Void {}
}
