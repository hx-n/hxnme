package hxn.me;

/**
	`Timer` counts seconds towards a duration. Each `tick` adds the seconds
	of a frame, such as `time.delta`, and returns the number of times that
	the timer reached its duration. A timer that repeats starts again each
	time, and keeps the seconds past the duration. One that does not repeat
	stops at its duration and sets `done`.

	```haxe
	if (spawner.timer.tick(time.delta) > 0)
		commands.spawn(Gem({value: 1}));
	```

	Keep a timer in a resource or in a field, not in a local variable, so
	that it counts across frames. It allocates nothing as it counts.
**/
class Timer {
	/** The seconds that the timer counts to. **/
	public final duration:Float;

	/** True if the timer starts again each time it reaches its duration. **/
	public final repeating:Bool;

	/** The seconds counted since the timer started, or since it last started again. **/
	public var elapsed(default, null) = 0.0;

	/** True if a timer that does not repeat reached its duration. A timer that repeats is never done. **/
	public var done(default, null) = false;

	/** While true, `tick` counts nothing. **/
	public var paused = false;

	/**
		Makes a timer of `duration` seconds. A timer that repeats needs a
		duration above 0.
	**/
	public function new(duration:Float, repeating = false) {
		if (repeating && !(duration > 0))
			throw 'a repeating timer needs a duration above 0, not $duration';
		if (!(duration >= 0))
			throw 'a timer needs a duration of 0 or more, not $duration';
		this.duration = duration;
		this.repeating = repeating;
	}

	/** The seconds left until the timer reaches its duration. **/
	public var remaining(get, never):Float;

	inline function get_remaining():Float
		return duration - elapsed;

	/** The part of the duration counted so far, from 0 to 1. **/
	public var progress(get, never):Float;

	inline function get_progress():Float
		return duration == 0 ? 1 : elapsed / duration;

	/**
		Adds `seconds`, and returns the number of times that the timer reached
		its duration: 0 or 1 if it does not repeat, and any number if it
		repeats. A paused or done timer returns 0.
	**/
	public function tick(seconds:Float):Int {
		if (paused || done || seconds < 0)
			return 0;
		elapsed += seconds;
		if (elapsed < duration)
			return 0;
		if (!repeating) {
			elapsed = duration;
			done = true;
			return 1;
		}
		var times = Math.floor(elapsed / duration);
		elapsed -= times * duration;
		return times;
	}

	/** Starts the timer again from 0, and clears `done`. **/
	public function reset():Void {
		elapsed = 0;
		done = false;
	}
}
