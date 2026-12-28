package hxn.me.tween;

import hxn.me.Res;
import hxn.me.Time;

/**
	`TweenSystems` moves each tween by the seconds of the frame, in `Update`.
	Systems that read tweened values in `Update`, or that read
	`TweenFinished` events, run after it, with
	`after = hxn.me.tween.TweenSystems`.
**/
class TweenSystems {
	@:system(Update, description = "Moves each tweened value by the seconds of the frame")
	static function advance(tweens:Tweens, time:Res<Time>)
		tweens.advance(time.delta);
}
