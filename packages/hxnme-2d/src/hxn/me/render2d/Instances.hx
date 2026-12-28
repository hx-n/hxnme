package hxn.me.render2d;

import haxe.io.Bytes;

/**
	`Instances` stores the instances of the 2D shader as a structure of arrays.
	Each field, such as `RECT` or `COLOR`, has its own array with four values
	for each instance, in the order of the inputs of `Shader`. The colors
	`COLOR` and `BORDER` take one byte for each value, which the GPU reads as 0
	to 1, and the other fields take four floats. Each array becomes one
	per-instance vertex buffer, so a change to one field uploads only that
	field.

	The field `TWEEN` holds the tween of a sprite of `Sprites`, which the
	shader moves on the GPU. It has three parts, which `set` and `get` take
	in place of a field: `MOTION`, `TIMING` and `FADE`. Instances whose
	`TIMING` is zero have no tween. The parts share one buffer, because a
	pipeline takes at most 8 vertex buffers.
**/
class Instances {
	/** `FIELDS` sets the number of fields. **/
	public static inline final FIELDS = 8;

	/** `DRAWN` gives the number of fields before `TWEEN`. `Draw` writes only these. **/
	public static inline final DRAWN = 7;

	public static inline final RECT = 0;
	public static inline final UV = 1;
	public static inline final COLOR = 2;
	public static inline final XFORM = 3;
	public static inline final SHAPE = 4;
	public static inline final RADIUS = 5;
	public static inline final BORDER = 6;

	/** The tween: `MOTION` at byte 0, `TIMING` at byte 16 and `FADE` at byte 32. **/
	public static inline final TWEEN = 7;

	/** The part of `TWEEN` that holds the rectangle at the end of the tween, as in `RECT`. **/
	public static inline final MOTION = 8;

	/**
		The part of `TWEEN` that holds the timing of the tween: its start and
		its duration, in seconds or frames, its mode, and the radians that it
		turns by. The mode is the curve's number in `hxn.me.math.Ease`, plus 32
		times the sum of 1 for a tween, 2 for frames, 4 for a yoyo and 8 for
		repeats.
	**/
	public static inline final TIMING = 9;

	/** The part of `TWEEN` that holds the color at the end of the tween, as in `COLOR`. **/
	public static inline final FADE = 10;

	/** `BYTES` gives the size in bytes of all the fields of one instance. **/
	public static inline final BYTES = 5 * 16 + 2 * 4 + 36;

	/** Returns whether `field`, or a part of `TWEEN`, holds a color, packed in four bytes. **/
	public static inline function packed(field:Int):Bool
		return field == COLOR || field == BORDER || field == FADE;

	/** Returns the bytes of `field` for one instance. **/
	public static inline function stride(field:Int):Int
		return field == TWEEN ? 36 : packed(field) ? 4 : 16;

	// Returns the field that holds `field` or the part of `TWEEN`.
	static inline function home(field:Int):Int
		return field > TWEEN ? TWEEN : field;

	// Returns the byte of `field` or the part of `TWEEN` in the bytes of instance `index`.
	static inline function offset(field:Int, index:Int):Int
		return index * stride(home(field)) + (field == TIMING ? 16 : field == FADE ? 32 : 0);

	public final fields:Array<Bytes> = [];
	public var length(default, null) = 0;
	public var capacity(default, null):Int;

	public function new(capacity = 256) {
		this.capacity = capacity;
		for (field in 0...FIELDS)
			fields.push(Bytes.alloc(capacity * stride(field)));
	}

	/** Adds an instance with every field zero, and returns its index. **/
	public function add():Int {
		if (length == capacity)
			grow(capacity * 2);
		for (field in 0...FIELDS)
			fields[field].fill(length * stride(field), stride(field), 0);
		return length++;
	}

	public function clear():Void
		length = 0;

	/** Writes the four values of `field` of instance `index`. The values of a color are from 0 to 1. **/
	public inline function set(field:Int, index:Int, a:Float, b:Float, c:Float, d:Float):Void {
		var bytes = fields[home(field)];
		if (packed(field)) {
			var at = offset(field, index);
			bytes.set(at, unit(a));
			bytes.set(at + 1, unit(b));
			bytes.set(at + 2, unit(c));
			bytes.set(at + 3, unit(d));
		} else {
			var at = offset(field, index);
			bytes.setFloat(at, a);
			bytes.setFloat(at + 4, b);
			bytes.setFloat(at + 8, c);
			bytes.setFloat(at + 12, d);
		}
	}

	// Returns `v`, from 0 to 1, as a byte from 0 to 255.
	static inline function unit(v:Float):Int
		return v <= 0 ? 0 : v >= 1 ? 255 : Math.round(v * 255);

	/** Writes `a` and `b` into `field` of instance `index`, from value `at` of the four. `field` is not a color. **/
	public inline function setPair(field:Int, index:Int, at:Int, a:Float, b:Float):Void {
		var bytes = fields[home(field)];
		var byte = offset(field, index) + at * 4;
		bytes.setFloat(byte, a);
		bytes.setFloat(byte + 4, b);
	}

	/** Returns value `at` of `field` of instance `index`. The values of a color are from 0 to 1. **/
	public inline function get(field:Int, index:Int, at:Int):Float
		return packed(field) ? fields[home(field)].get(offset(field, index) + at) / 255 : fields[home(field)].getFloat(offset(field, index) + at * 4);

	/** Copies every field of instance `from` over instance `to`. **/
	public function copy(from:Int, to:Int):Void
		for (field in 0...FIELDS) {
			var f = fields[field], size = stride(field);
			f.blit(to * size, f, from * size, size);
		}

	/** Removes the last instance. **/
	public function pop():Void
		length--;

	function grow(to:Int):Void {
		for (i in 0...FIELDS) {
			var bigger = Bytes.alloc(to * stride(i));
			bigger.blit(0, fields[i], 0, length * stride(i));
			fields[i] = bigger;
		}
		capacity = to;
	}
}
