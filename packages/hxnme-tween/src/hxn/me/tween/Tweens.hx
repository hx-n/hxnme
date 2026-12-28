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
	number of times it runs again (-1 for no end), and `yoyo`, true to run
	each repeat backwards from the one before.

	When the tweens of a call reach their values for the last time, the
	call's `TweenFinished` event tells systems. A tween ends without an
	event when its entity is despawned or loses the component. `TweenSystems`
	moves the tweens once a frame, and the tweens allocate nothing as they move.
**/
@:hxnme.parameter
@:hxnme.writes("hxn.me.entities.World")
class Tweens {
	#if !macro
	// A tween has run its delay and read its starting values.
	static inline final STARTED = 1;
	// A tween runs from its end to its start, in a yoyo.
	static inline final BACKWARDS = 2;
	static inline final YOYO = 4;
	// The first tween of a call sends the call's event.
	static inline final REPORTS = 8;

	/** The number of tweens that run or wait for their delay. **/
	public var count(default, null) = 0;

	final world:World;
	final finished:Events<TweenFinished>;

	// One entry of each array for each tween, and 4 values of `starts` and `ends`.
	final entities:Array<Entity> = [];
	final tracks:Array<Track> = [];
	final starts:Array<Float> = [];
	final ends:Array<Float> = [];
	final elapsed:Array<Float> = [];
	final durations:Array<Float> = [];
	final delays:Array<Float> = [];
	final eases:Array<Ease> = [];
	final repeats:Array<Int> = [];
	final flags:Array<Int> = [];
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
		is an object literal with `ease`, `delay`, `repeat` and `yoyo`.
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
		for (i in 0...count)
			if (entities[i] == entity)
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
			repeat:Int, yoyo:Bool):Void {
		var i = 0;
		while (i < count && !(entities[i] == entity && tracks[i] == track))
			i++;
		if (i == count) {
			count++;
			entities[i] = entity;
			tracks[i] = track;
		}
		// The end of a rotation is a unit quaternion.
		if (track.size == 4) {
			var length = Math.sqrt(a * a + b * b + c * c + d * d);
			if (!(length > 0))
				throw 'a tween of a rotation needs a quaternion that is not 0';
			a /= length;
			b /= length;
			c /= length;
			d /= length;
		}
		var at = i * 4;
		ends[at] = a;
		ends[at + 1] = b;
		ends[at + 2] = c;
		ends[at + 3] = d;
		starts[at] = starts[at + 1] = starts[at + 2] = starts[at + 3] = 0;
		elapsed[i] = 0;
		durations[i] = duration;
		delays[i] = delay;
		eases[i] = ease;
		repeats[i] = repeat;
		flags[i] = (yoyo ? YOYO : 0) | (reports ? REPORTS : 0);
		reports = false;
	}

	/** Stops the tweens of `entity`, of the component `id` only if it is 0 or more. The macro of `cancel` calls it. **/
	@:noCompletion public function stop(entity:Entity, id:Int):Void {
		var i = 0;
		while (i < count)
			if (entities[i] == entity && (id < 0 || tracks[i].componentId() == id))
				removeAt(i);
			else
				i++;
	}

	/** Moves each tween by `seconds`. `TweenSystems` calls it once a frame. **/
	public function advance(seconds:Float):Void {
		var i = 0;
		while (i < count) {
			var entity = entities[i];
			var track = tracks[i];
			var table = world.tableOfEntity(entity);
			if (table == null || !table.has(track.componentId())) {
				removeAt(i);
				continue;
			}
			var row = world.rowOfEntity(entity);
			var step = seconds;
			var delay = delays[i];
			if (delay > 0) {
				if (step < delay) {
					delays[i] = delay - step;
					i++;
					continue;
				}
				delays[i] = 0;
				step -= delay;
			}
			var flag = flags[i];
			var at = i * 4;
			if (flag & STARTED == 0) {
				track.read(table, row, starts, at);
				flag |= STARTED;
			}
			var duration = durations[i];
			var time = elapsed[i] + step;
			var done = false;
			while (time >= duration) {
				var repeat = repeats[i];
				if (repeat == 0) {
					done = true;
					break;
				}
				if (repeat > 0)
					repeats[i] = repeat - 1;
				time -= duration;
				if (flag & YOYO != 0)
					flag ^= BACKWARDS;
			}
			var progress = done ? 1.0 : time / duration;
			if (flag & BACKWARDS != 0)
				progress = 1 - progress;
			track.write(table, row, starts, ends, at, eases[i].apply(progress));
			if (done) {
				if (flag & REPORTS != 0)
					finished.push(new TweenFinished(entity, track.component));
				removeAt(i);
				continue;
			}
			elapsed[i] = time;
			flags[i] = flag;
			i++;
		}
	}

	// Moves the last tween into slot `i`.
	function removeAt(i:Int):Void {
		var last = --count;
		if (i != last) {
			entities[i] = entities[last];
			tracks[i] = tracks[last];
			for (k in 0...4) {
				starts[i * 4 + k] = starts[last * 4 + k];
				ends[i * 4 + k] = ends[last * 4 + k];
			}
			elapsed[i] = elapsed[last];
			durations[i] = durations[last];
			delays[i] = delays[last];
			eases[i] = eases[last];
			repeats[i] = repeats[last];
			flags[i] = flags[last];
		}
		tracks[last] = null;
	}
	#end
}
