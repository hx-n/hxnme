package hxn.me.tween;

#if macro
import haxe.macro.Expr;
#else
import hxn.me.Events;
import hxn.me.entities.Entity;
import hxn.me.entities.World;
import hxn.me.math.Ease;
#end

/**
	`Tweens` moves fields of components to new values over time. Systems take
	it as a parameter.

	```haxe
	tweens.to(gem, Transform({sx: 1.5, sy: 1.5}), 0.3, {ease: BackOut, repeat: -1, yoyo: true});
	tweens.to(door, Transform({qz: Math.sin(angle / 2), qw: Math.cos(angle / 2)}), 1, {ease: SineInOut, delay: 0.5});
	```

	Each field that `to` gives is a tween, and each tween moves the field from
	the value that it has when the tween starts. A tween animates fields of
	type `Float` or `Single`. In a component with the fields `qx`, `qy`,
	`qz` and `qw`, such as `Transform`, a value that gives any of them turns
	the rotation that they hold along the shorter arc, and the ones that it
	leaves out are 0. A new tween of a field replaces the tween that
	animates it.

	The options of `to` are `ease`, an `hxn.me.math.Ease` curve (`Linear` by
	default), `delay`, the seconds before the tween starts, `repeat`, the
	number of times it runs again (-1 for no end), `yoyo`, true to run each
	repeat backwards from the one before, and `frames`, true to count the
	duration and the delay in frames instead of seconds. Each tween that
	counts frames moves by the same step in each frame, whatever the frame
	rate.

	When the tweens of a call reach their values for the last time, the
	call's `TweenFinished` event tells systems. A tween ends without an
	event when its entity is despawned or loses the component. `TweenSystems`
	moves the tweens once a frame, and the tweens allocate nothing as they move.
	The tweens of one field are stored together, and each frame writes them
	in one pass over the field's column.
**/
@:hxnme.parameter
@:hxnme.writes("hxn.me.entities.World")
class Tweens {
	#if !macro
	/** The number of tweens that run or wait for their delay. **/
	public var count(default, null) = 0;

	final world:World;
	final finished:Events<TweenFinished>;

	// The lane of each track, by the track's number, and the lanes in the order that they were made.
	final byTrack:Array<Null<Lane>> = [];
	final lanes:Array<Lane> = [];
	// The tween that a call adds next sends the call's event.
	var reports = false;

	public function new(world:World, finished:Events<TweenFinished>) {
		this.world = world;
		this.finished = finished;
	}
	#end

	/**
		Moves the fields of `entity` that `component` gives, such as
		`Transform({x: 10})`, to those values in `duration` seconds. `options`
		is an object literal with `ease`, `delay`, `repeat`, `yoyo` and `frames`.
	**/
	public macro function to(self:Expr, entity:Expr, component:Expr, duration:Expr, ?options:Expr):Expr
		return hxn.me.tween.macro.TweenMacros.to(self, entity, component, duration, options);

	/**
		Stops the tweens of `entity`, or only those that animate `component`
		when it is given, such as `Transform`. The fields keep the values that
		they have, and the tweens send no event.
	**/
	public macro function cancel(self:Expr, entity:Expr, ?component:Expr):Expr
		return hxn.me.tween.macro.TweenMacros.cancel(self, entity, component);

	#if !macro
	/** Returns true if a tween animates `entity` or waits for its delay. **/
	public function animates(entity:Entity):Bool {
		for (lane in lanes)
			if (lane.find(entity) >= 0)
				return true;
		return false;
	}

	/** Starts the next call to `to`. The macro of `to` calls it. **/
	@:noCompletion public function begin(duration:Float, delay:Float, repeat:Int):Void {
		if (!(duration >= 0))
			throw 'a tween needs a duration of 0 or more, not $duration';
		if (repeat != 0 && !(duration > 0))
			throw 'a tween that repeats needs a duration above 0, not $duration';
		if (!(delay >= 0))
			throw 'a tween needs a delay of 0 or more, not $delay';
		if (repeat < -1)
			throw 'a tween repeats -1 times for no end, 0 or more times, not $repeat';
		reports = true;
	}

	/**
		Adds the tween of `track` on `entity` to the values `a` to `d`, or
		replaces the tween that animates the same field. The macro of `to`
		calls it after `begin`.
	**/
	@:noCompletion public function add(entity:Entity, track:Track, a:Float, b:Float, c:Float, d:Float, duration:Float, ease:Ease, delay:Float,
			repeat:Int, yoyo:Bool, frames:Bool):Void {
		var lane = byTrack[track.number];
		if (lane == null) {
			lane = new Lane(track);
			byTrack[track.number] = lane;
			lanes.push(lane);
		}
		var before = lane.count;
		var i = lane.slot(entity);
		count += lane.count - before;
		var size = track.size;
		var at = i * size;
		if (size == 4) {
			// The end of a rotation is a unit quaternion.
			var length = Math.sqrt(a * a + b * b + c * c + d * d);
			if (!(length > 0))
				throw 'a tween of a rotation needs a quaternion that is not 0';
			lane.ends[at] = a / length;
			lane.ends[at + 1] = b / length;
			lane.ends[at + 2] = c / length;
			lane.ends[at + 3] = d / length;
			lane.starts[at] = lane.starts[at + 1] = lane.starts[at + 2] = lane.starts[at + 3] = 0;
		} else {
			lane.ends[at] = a;
			lane.starts[at] = 0;
		}
		lane.elapsed[i] = 0;
		lane.durations[i] = duration;
		lane.delays[i] = delay;
		lane.eases[i] = ease;
		lane.repeats[i] = repeat;
		lane.flags[i] = (yoyo ? Lane.YOYO : 0) | (reports ? Lane.REPORTS : 0) | (frames ? Lane.FRAMES : 0);
		reports = false;
	}

	/** Stops the tweens of `entity`, of the component `id` only if it is 0 or more. The macro of `cancel` calls it. **/
	@:noCompletion public function stop(entity:Entity, id:Int):Void {
		for (lane in lanes)
			if (id < 0 || lane.track.componentId() == id) {
				var i = lane.find(entity);
				if (i >= 0) {
					lane.removeAt(i);
					count--;
				}
			}
	}

	/** Moves each tween by `seconds`, or by one frame if it counts frames. `TweenSystems` calls it once a frame. **/
	public function advance(seconds:Float):Void {
		for (lane in lanes) {
			if (lane.count == 0)
				continue;
			lane.advance(world, seconds);
			if (lane.ended > 0)
				count -= lane.settle(finished);
		}
	}
	#end
}
