package hxn.me.tween;

import hxn.me.entities.Table;

/**
	`Track` gives `Tweens` the buffers of what one tween animates: one
	`Float` or `Single` field of a component, or the rotation that the
	fields `qx`, `qy`, `qz` and `qw` hold. The macro of `Tweens.to`
	generates one subclass for each, with one instance.
**/
abstract class Track {
	static var made = 0;

	/** The number of values that the track animates: 1 for a field, 4 for a rotation. **/
	public final size:Int;

	/** The path of the component, such as `hxn.me.entities.Transform`. **/
	public final component:String;

	/** The number of the track, from 0, in the order that the tracks were made. **/
	public final number:Int;

	/** Bit `k` is set when value `k` is a `Single` field, and clear when it is a `Float` field. **/
	public final singles:Int;

	function new(size:Int, component:String, singles:Int) {
		this.size = size;
		this.component = component;
		this.singles = singles;
		number = made++;
	}

	/** Returns the number of the component. **/
	public abstract function componentId():Int;

	/**
		Sets the buffers of `lane` to those of the column of `table`: for
		value `k`, `lane.narrow<k>` if the value is a `Single` field, and
		`lane.wide<k>` if it is a `Float` field. Returns false if the table
		has no column of the component.
	**/
	public abstract function buffers(table:Table, lane:Lane):Bool;

	/** Returns the value at `share` of the way from `a` to `b`, and `b` itself at a share of 1. **/
	public static inline function mix(a:Float, b:Float, share:Float):Float
		return share == 1 ? b : a + (b - a) * share;

	/**
		Sets `out[0]` to `out[3]` to the rotation at `share` of the way from
		the unit quaternion in `from` to the one in `to`, both read at `at`,
		along the shorter arc. The result is a unit quaternion.
	**/
	public static function slerp(from:Array<Float>, to:Array<Float>, at:Int, share:Float, out:Array<Float>):Void {
		var ax = from[at], ay = from[at + 1], az = from[at + 2], aw = from[at + 3];
		var bx = to[at], by = to[at + 1], bz = to[at + 2], bw = to[at + 3];
		var dot = ax * bx + ay * by + az * bz + aw * bw;
		if (dot < 0) {
			dot = -dot;
			bx = -bx;
			by = -by;
			bz = -bz;
			bw = -bw;
		}
		var wa = 1 - share, wb = share;
		// Close rotations blend linearly, where the sine below loses precision.
		if (dot < 0.9995) {
			var angle = Math.acos(dot);
			var sin = Math.sin(angle);
			wa = Math.sin(wa * angle) / sin;
			wb = Math.sin(wb * angle) / sin;
		}
		var x = ax * wa + bx * wb, y = ay * wa + by * wb, z = az * wa + bz * wb, w = aw * wa + bw * wb;
		var length = Math.sqrt(x * x + y * y + z * z + w * w);
		if (length == 0)
			length = 1;
		out[0] = x / length;
		out[1] = y / length;
		out[2] = z / length;
		out[3] = w / length;
	}
}
