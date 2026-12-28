package hxn.me.tween;

/**
	`TweenPlugin` gives systems `Tweens` as a parameter, and moves the tweened
	values in `TweenSystems` once a frame.
**/
@:plugin("hxnme-tween", description = "Moves component fields to new values over time, with easing curves")
@:systems(TweenSystems)
class TweenPlugin {
	public function new() {}

	public function start():Void {}
}
