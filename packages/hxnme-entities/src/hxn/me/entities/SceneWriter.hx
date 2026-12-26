package hxn.me.entities;

import haxe.Exception;
import haxe.io.FPHelper;

/**
	`SceneWriter` writes component values as JSON, for the `write` method of
	each column. It gives each entity that a field refers to an id, such as
	`e1`, in the order of the first reference.
**/
class SceneWriter {
	/** The path of the component that the writer writes, for errors. **/
	public var component = "";

	var buffer = new StringBuf();
	// Holds, for each open object or array, whether it has no item yet.
	final empty:Array<Bool> = [];
	var afterKey = false;
	var lastKey = "";
	final saved:Map<Int, Bool>;
	final ids = new Map<Int, String>();
	var next = 1;

	/** Makes a writer whose entity fields can refer to the entities in `saved`. Others are written as null. **/
	public function new(saved:Map<Int, Bool>) {
		this.saved = saved;
	}

	/** Returns the id of `entity` if a field referred to it, or null. **/
	public function idOf(entity:Entity):Null<String>
		return ids.get(cast entity);

	/** Returns the text written since the last call, and starts again. **/
	public function take():String {
		var text = buffer.toString();
		buffer = new StringBuf();
		return text;
	}

	public function beginObject():Void {
		item();
		buffer.add("{");
		empty.push(true);
	}

	public function endObject():Void {
		empty.pop();
		buffer.add("}");
	}

	public function beginArray():Void {
		item();
		buffer.add("[");
		empty.push(true);
	}

	public function endArray():Void {
		empty.pop();
		buffer.add("]");
	}

	/** Writes the key of the next value of the open object. **/
	public function key(name:String):Void {
		item();
		quote(name);
		buffer.add(": ");
		afterKey = true;
		lastKey = name;
	}

	public function nothing():Void {
		item();
		buffer.add("null");
	}

	/** Writes `value` with the fewest digits that read back as the same Float, or the same Single if `single` is true. **/
	public function float(value:Float, single:Bool):Void {
		var text = number(value, single);
		if (text == null)
			throw new Exception('the component $component cannot be saved: its field $lastKey is $value, which JSON cannot hold');
		item();
		buffer.add(text);
	}

	public function int(value:Int):Void {
		item();
		buffer.add(Std.string(value));
	}

	public function uint(value:UInt):Void {
		item();
		buffer.add(number((value : Float), false));
	}

	public function bool(value:Bool):Void {
		item();
		buffer.add(value ? "true" : "false");
	}

	public function string(value:String):Void {
		item();
		quote(value);
	}

	/** Writes the id of `entity`, or null if it is `Entity.NONE` or not one of the saved entities. **/
	public function entity(value:Entity):Void {
		item();
		var index:Int = cast value;
		if (index < 0 || !saved.exists(index)) {
			buffer.add("null");
			return;
		}
		var id = ids.get(index);
		if (id == null) {
			id = "e" + next++;
			ids.set(index, id);
		}
		quote(id);
	}

	/** Returns the error for the field `field` of type `type`, which no scene holds. **/
	public function unsupported(component:String, field:String, type:String):Exception
		return new Exception('the component $component cannot be saved: its field $field has the type $type, which a scene cannot hold. Mark the field @:transient @:optional to leave it out');

	// Writes the separator before a value, unless it follows its key or opens the container.
	function item():Void {
		if (afterKey) {
			afterKey = false;
			return;
		}
		var last = empty.length - 1;
		if (last < 0)
			return;
		if (!empty[last])
			buffer.add(", ");
		empty[last] = false;
	}

	function quote(text:String):Void
		buffer.add(quoted(text));

	/** Returns `text` as a JSON string. **/
	public static function quoted(text:String):String {
		var out = new StringBuf();
		out.addChar('"'.code);
		for (i in 0...text.length) {
			var c = StringTools.fastCodeAt(text, i);
			switch c {
				case '"'.code:
					out.add('\\"');
				case '\\'.code:
					out.add("\\\\");
				case '\n'.code:
					out.add("\\n");
				case '\r'.code:
					out.add("\\r");
				case '\t'.code:
					out.add("\\t");
				case _ if (c < 0x20):
					out.add("\\u" + StringTools.hex(c, 4));
				case _:
					out.addChar(c);
			}
		}
		out.addChar('"'.code);
		return out.toString();
	}

	/**
		Returns `value` as a JSON number with the fewest significant digits
		that read back as the same Float, or as the same Single if `single`
		is true, or null for NaN and the infinities. It scales by exact powers
		of ten, so each runtime gives the same digits.
	**/
	public static function number(value:Float, single:Bool):Null<String> {
		if (Math.isNaN(value) || !Math.isFinite(value))
			return null;
		if (value == 0)
			return "0";
		var sign = value < 0 ? "-" : "";
		var size = Math.abs(value);
		if (size == Math.ffloor(size) && size < 1e15)
			return sign + whole(size);
		for (precision in 1...(single ? 10 : 18)) {
			var text = digits(size, precision);
			if (text != null && readsBack(sign + text, value, single))
				return sign + text;
		}
		return Std.string(value);
	}

	static function readsBack(text:String, value:Float, single:Bool):Bool {
		var back = Std.parseFloat(text);
		return single ? FPHelper.floatToI32(back) == FPHelper.floatToI32(value) : back == value;
	}

	// Returns `size`, a positive number, with `precision` significant digits, or null if its exponent is outside the exact powers of ten.
	static function digits(size:Float, precision:Int):Null<String> {
		var exponent = -22;
		while (exponent < 22 && power(exponent + 1) <= size)
			exponent++;
		if (power(exponent) > size)
			return null;
		var shift = precision - 1 - exponent;
		if (shift > 22 || shift < -22)
			return null;
		var scaled = Math.fround(shift >= 0 ? size * power(shift) : size / power(-shift));
		if (scaled >= power(precision)) {
			scaled = Math.fround(scaled / 10);
			shift--;
		}
		var text = whole(scaled);
		if (shift <= 0) {
			for (_ in 0...-shift)
				text += "0";
			return text;
		}
		while (text.length <= shift)
			text = "0" + text;
		var point = text.length - shift;
		var fraction = text.substr(point);
		var end = fraction.length;
		while (end > 0 && fraction.charCodeAt(end - 1) == "0".code)
			end--;
		fraction = fraction.substr(0, end);
		return fraction == "" ? text.substr(0, point) : text.substr(0, point) + "." + fraction;
	}

	// Returns 10 to the power `exponent`, from -22 to 22, each one exact or correctly rounded.
	static function power(exponent:Int):Float {
		var p = 1.0;
		for (_ in 0...(exponent < 0 ? -exponent : exponent))
			p *= 10;
		return exponent < 0 ? 1 / p : p;
	}

	// Returns the digits of `size`, a whole number below 2 to the 63.
	static function whole(size:Float):String {
		if (size < 2147483648.0)
			return Std.string(Std.int(size));
		var text = "";
		var rest = size;
		while (rest >= 1) {
			var digit = rest % 10;
			text = Std.int(digit) + text;
			rest = (rest - digit) / 10;
		}
		return text;
	}
}
