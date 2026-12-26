package hxn.me.entities;

import haxe.Exception;

/**
	`SceneReader` converts the values of a parsed scene to the types of
	component fields, for the `read` method of each column. Its errors give
	the file, the entity, the component and the field.
**/
class SceneReader {
	/** The file of the scene, for errors. **/
	public final source:String;

	/** The entity that the reader reads, for errors, such as `the entity "player"`. **/
	public var place = "";

	final ids:Map<String, Int>;
	var component = "";
	var name = "";

	/** Makes a reader of `source`, whose entities have the indices that `ids` gives for their ids. **/
	public function new(source:String, ids:Map<String, Int>) {
		this.source = source;
		this.ids = ids;
	}

	/** Starts the value of `component`. It throws unless the value is an object with only fields in `fields`. **/
	public function begin(value:Dynamic, component:String, fields:Array<String>):Void {
		this.component = component;
		name = "";
		if (!isObject(value))
			throw fail('the value of $component is not an object');
		var given = Reflect.fields(value);
		given.sort(Reflect.compare);
		for (field in given)
			if (!fields.contains(field))
				throw fail('$component has no field $field');
	}

	/** Returns true if `value` has the field `field`. **/
	public inline function has(value:Dynamic, field:String):Bool
		return Reflect.hasField(value, field);

	/** Returns the field `field` of `value`, and makes it the field that errors refer to. **/
	public function field(value:Dynamic, field:String):Dynamic {
		name = field;
		return Reflect.field(value, field);
	}

	/** Returns the error for a value without the field `field`, which the component needs. **/
	public function lacks(field:String):Exception
		return fail('the value of $component lacks the field $field');

	/** Returns the error for a field of type `type`, which no scene holds. **/
	public function unsupported(type:String):Exception
		return fail('$component.$name has the type $type, which a scene cannot hold: mark the field @:transient @:optional to leave it out');

	public function float(value:Dynamic):Float {
		if (!(value is Float))
			throw expected("a number");
		return value;
	}

	public function int(value:Dynamic):Int {
		if (value is Int)
			return value;
		var n = float(value);
		if (n != Math.ffloor(n) || n < -2147483648.0 || n > 2147483647.0)
			throw expected("an Int");
		return Std.int(n);
	}

	public function uint(value:Dynamic):UInt {
		var n = float(value);
		if (n != Math.ffloor(n) || n < 0 || n > 4294967295.0)
			throw expected("a UInt");
		return cast Std.int(n >= 2147483648.0 ? n - 4294967296.0 : n);
	}

	public function bool(value:Dynamic):Bool {
		if (!(value is Bool))
			throw expected("true or false");
		return value;
	}

	public function string(value:Dynamic):String {
		if (value == null)
			return null;
		if (!(value is String))
			throw expected("a string");
		return value;
	}

	public function array(value:Dynamic):Array<Dynamic> {
		if (!(value is Array))
			throw expected("an array");
		return value;
	}

	/** Returns the entity that `value`, the id of an entity of the scene, refers to, as its index in the scene. Null gives `Entity.NONE`. **/
	public function entity(value:Dynamic):Entity {
		if (value == null)
			return Entity.NONE;
		if (!(value is String))
			throw expected("the id of an entity");
		var index = ids.get(value);
		if (index == null)
			throw fail('$component.$name refers to the entity "$value", which the scene does not have');
		return cast index;
	}

	/** Returns an error about the entity that the reader reads. **/
	public function fail(message:String):Exception
		return new Exception(place == "" ? '$source: $message' : '$source, $place: $message');

	/** Returns the entity that `map` gives for `entity`, an index in a scene, or `entity` if it is `Entity.NONE`. **/
	public static inline function relink(entity:Entity, map:Array<Int>):Entity {
		var index:Int = cast entity;
		return index < 0 ? entity : cast map[index];
	}

	/** Returns true if `value` is an object that `haxe.Json` parsed. **/
	public static function isObject(value:Dynamic):Bool
		return value != null && Reflect.isObject(value) && !(value is String) && !(value is Array);

	function expected(what:String):Exception
		return fail('$component.$name is not $what');
}
