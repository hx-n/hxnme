package hxn.me.render2d;

import hxn.me.math.Ease;

/**
	`Shares` computes the values of the tweens of `Sprites` on the CPU, as
	the shader computes them on the GPU.
**/
class Shares {
	/** Returns the value at `share` of the way from `a` to `b`, and `b` itself at a share of 1. **/
	public static inline function mix(a:Float, b:Float, share:Float):Float
		return share == 1 ? b : a + (b - a) * share;

	/** Returns the color 0xRRGGBB at `share` of the way from `a` to `b`, each channel clamped to 0 to 255. **/
	public static function mixColor(a:Int, b:Int, share:Float):Int {
		var color = 0;
		for (shift in [16, 8, 0]) {
			var c = Math.round(mix((a >> shift) & 0xFF, (b >> shift) & 0xFF, share));
			color |= (c < 0 ? 0 : c > 255 ? 255 : c) << shift;
		}
		return color;
	}

	/** Returns the share of the curve in `mode`, as `Instances.TIMING` holds it, at `progress`. **/
	public static inline function ease(mode:Float, progress:Float):Float
		return (cast(Std.int(mode) & 31) : Ease).apply(progress);

	/** Returns the share at `now` of a tween that starts at `start`, lasts `duration` and has `mode`, as `Instances.TIMING` holds them. **/
	public static function share(start:Float, duration:Float, mode:Float, now:Float):Float {
		var bits = Std.int(mode) >> 5;
		var t = Math.max(now - start, 0) / Math.max(duration, 0.000001);
		var progress = Math.min(t, 1);
		if (bits & 8 != 0) {
			var cycle = Math.floor(t);
			progress = t - cycle;
			if (bits & 4 != 0 && cycle % 2 == 1)
				progress = 1 - progress;
		}
		return ease(mode, progress);
	}
}
