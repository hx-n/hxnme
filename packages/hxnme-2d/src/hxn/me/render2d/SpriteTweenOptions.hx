package hxn.me.render2d;

import hxn.me.math.Ease;

/**
	`SpriteTweenOptions` gives the options of `Sprites.tween`, which are
	those of the tweens of hxnme-tween.
**/
typedef SpriteTweenOptions = {
	/** The curve of the tween, such as `QuadOut`. `Linear` by default. **/
	?ease:Ease,

	/** The seconds before the tween starts, or the frames with `frames`. 0 by default. **/
	?delay:Float,

	/** The number of times that the tween runs again after the first time, or -1 to repeat with no end. 0 by default. **/
	?repeat:Int,

	/** True to run each repeat in the other direction. **/
	?yoyo:Bool,

	/** True to count the duration and the delay in frames instead of seconds. **/
	?frames:Bool
}
