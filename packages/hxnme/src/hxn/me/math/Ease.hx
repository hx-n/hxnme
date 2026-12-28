package hxn.me.math;

/**
	`Ease` maps the progress of an animation, from 0 to 1, to the share of
	the change that it shows. `Linear` shows the progress as it is. Each `In`
	curve starts slowly, each `Out` curve ends slowly, and each `InOut`
	curve does both. `Back` goes past its ends, `Elastic` swings around
	the end, and `Bounce` bounces at the end.

	```haxe
	var x = from + (to - from) * Ease.QuadOut.apply(progress);
	```
**/
enum abstract Ease(Int) {
	var Linear;
	var QuadIn;
	var QuadOut;
	var QuadInOut;
	var CubicIn;
	var CubicOut;
	var CubicInOut;
	var SineIn;
	var SineOut;
	var SineInOut;
	var ExpoIn;
	var ExpoOut;
	var ExpoInOut;
	var BackIn;
	var BackOut;
	var BackInOut;
	var ElasticOut;
	var BounceOut;

	// The overshoot of the Back curves.
	static inline final BACK = 1.70158;

	/** Returns the share of the change at `progress`, which is clamped to 0 to 1. Each curve gives 0 at 0 and 1 at 1. **/
	public function apply(progress:Float):Float {
		var t = progress < 0 ? 0.0 : progress > 1 ? 1.0 : progress;
		return switch (cast this : Ease) {
			case Linear: t;
			case QuadIn: t * t;
			case QuadOut: t * (2 - t);
			case QuadInOut: t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
			case CubicIn: t * t * t;
			case CubicOut:
				var u = 1 - t;
				1 - u * u * u;
			case CubicInOut:
				if (t < 0.5) 4 * t * t * t else {
					var u = 1 - t;
					1 - 4 * u * u * u;
				}
			case SineIn: 1 - Math.cos(t * Math.PI / 2);
			case SineOut: Math.sin(t * Math.PI / 2);
			case SineInOut: (1 - Math.cos(t * Math.PI)) / 2;
			case ExpoIn: t == 0 ? 0 : Math.pow(2, 10 * t - 10);
			case ExpoOut: t == 1 ? 1 : 1 - Math.pow(2, -10 * t);
			case ExpoInOut:
				if (t == 0 || t == 1) t else if (t < 0.5) Math.pow(2, 20 * t - 10) / 2 else 1 - Math.pow(2, 10 - 20 * t) / 2;
			case BackIn: t * t * ((BACK + 1) * t - BACK);
			case BackOut:
				var u = t - 1;
				1 + u * u * ((BACK + 1) * u + BACK);
			case BackInOut:
				var s = BACK * 1.525;
				if (t < 0.5) 2 * t * t * ((s + 1) * 2 * t - s) else {
					var u = 2 * t - 2;
					(u * u * ((s + 1) * u + s) + 2) / 2;
				}
			case ElasticOut:
				if (t == 0 || t == 1) t else Math.pow(2, -10 * t) * Math.sin((10 * t - 0.75) * (2 * Math.PI / 3)) + 1;
			case BounceOut: bounce(t);
		}
	}

	static function bounce(t:Float):Float {
		if (t < 1 / 2.75)
			return 7.5625 * t * t;
		if (t < 2 / 2.75) {
			var u = t - 1.5 / 2.75;
			return 7.5625 * u * u + 0.75;
		}
		if (t < 2.5 / 2.75) {
			var u = t - 2.25 / 2.75;
			return 7.5625 * u * u + 0.9375;
		}
		var u = t - 2.625 / 2.75;
		return 7.5625 * u * u + 0.984375;
	}
}
