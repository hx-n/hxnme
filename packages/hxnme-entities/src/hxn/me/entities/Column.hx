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
}
