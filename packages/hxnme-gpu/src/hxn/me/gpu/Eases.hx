package hxn.me.gpu;

/**
	`Eases` holds the curves of `hxn.me.math.Ease`, for shaders that
	`@:import` it. `ease(curve, progress)` returns the same share as
	`Ease.apply`, where `curve` is the curve's number in `Ease`, from 0 for
	`Linear` to 17 for `BounceOut`.
**/
class Eases implements hxn.gpu.Shader {
	static var SRC = {
		/** Returns the share of the change at `progress`, clamped to 0 to 1, for the curve numbered `curve`. **/
		function ease(curve:Float, progress:Float):Float {
			var t = clamp(progress, 0., 1.);
			var c = floor(curve + 0.5);
			var u = 1. - t;
			// The overshoot of the Back curves, and of BackInOut.
			var back = 1.70158;
			var backs = back * 1.525;
			var s = t;
			if (c == 1.)
				s = t * t;
			else if (c == 2.)
				s = t * (2. - t);
			else if (c == 3.)
				s = t < 0.5 ? 2. * t * t : 1. - 2. * u * u;
			else if (c == 4.)
				s = t * t * t;
			else if (c == 5.)
				s = 1. - u * u * u;
			else if (c == 6.)
				s = t < 0.5 ? 4. * t * t * t : 1. - 4. * u * u * u;
			else if (c == 7.)
				s = 1. - cos(t * 1.5707963267948966);
			else if (c == 8.)
				s = sin(t * 1.5707963267948966);
			else if (c == 9.)
				s = (1. - cos(t * 3.141592653589793)) * 0.5;
			else if (c == 10.)
				s = t == 0. ? 0. : pow(2., 10. * t - 10.);
			else if (c == 11.)
				s = t == 1. ? 1. : 1. - pow(2., -10. * t);
			else if (c == 12.) {
				if (t == 0. || t == 1.)
					s = t;
				else if (t < 0.5)
					s = pow(2., 20. * t - 10.) * 0.5;
				else
					s = 1. - pow(2., 10. - 20. * t) * 0.5;
			} else if (c == 13.)
				s = t * t * ((back + 1.) * t - back);
			else if (c == 14.) {
				var v = t - 1.;
				s = 1. + v * v * ((back + 1.) * v + back);
			} else if (c == 15.) {
				if (t < 0.5)
					s = 2. * t * t * ((backs + 1.) * 2. * t - backs);
				else {
					var v = 2. * t - 2.;
					s = (v * v * ((backs + 1.) * v + backs) + 2.) * 0.5;
				}
			} else if (c == 16.) {
				if (t == 0. || t == 1.)
					s = t;
				else
					s = pow(2., -10. * t) * sin((10. * t - 0.75) * 2.0943951023931953) + 1.;
			} else if (c == 17.)
				s = bounce(t);
			return s;
		}

		/** Returns the share of `BounceOut` at `t`, from 0 to 1. **/
		function bounce(t:Float):Float {
			var s = 0.;
			if (t < 1. / 2.75)
				s = 7.5625 * t * t;
			else if (t < 2. / 2.75) {
				var v = t - 1.5 / 2.75;
				s = 7.5625 * v * v + 0.75;
			} else if (t < 2.5 / 2.75) {
				var v = t - 2.25 / 2.75;
				s = 7.5625 * v * v + 0.9375;
			} else {
				var v = t - 2.625 / 2.75;
				s = 7.5625 * v * v + 0.984375;
			}
			return s;
		}
	};
}
