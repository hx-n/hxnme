package hxn.me.tween;

import hxn.Float32Buffer;
import hxn.Float64Buffer;
import hxn.me.entities.Entity;
import hxn.me.entities.Table;
import hxn.me.entities.World;
import hxn.me.math.Ease;

/**
	`Lane` holds the tweens of one `Track` in `Tweens`, as parallel arrays
	with one entry for each tween and `track.size` values of `starts` and
	`ends`. `advance` moves and writes every tween of the lane in one pass.
	It asks the track for the buffers of a column only when the table
	changes from one tween to the next, so the pass makes no call to
	generated code for each tween.
**/
@:allow(hxn.me.tween)
class Lane {
	// The tween read its starting values.
	static inline final STARTED = 1;
	// The tween runs from its end to its start, in a yoyo.
	static inline final BACKWARDS = 2;
	static inline final YOYO = 4;
	// The tween sends the event of its call when it ends.
	static inline final REPORTS = 8;
	// The duration and the delay count frames.
	static inline final FRAMES = 16;
	// The tween reached its values for the last time.
	static inline final DONE = 32;
	// The entity of the tween was despawned or lost the component.
	static inline final GONE = 64;

	final track:Track;

	/** The number of tweens in the lane. **/
	public var count(default, null) = 0;

	// The number of tweens that ended or lost their entity in this frame.
	var ended = 0;

	final entities:Array<Entity> = [];
	final starts:Array<Float> = [];
	final ends:Array<Float> = [];
	final flags:Array<Int> = [];
	final elapsed:Array<Float> = [];
	final durations:Array<Float> = [];
	final delays:Array<Float> = [];
	final eases:Array<Ease> = [];
	final repeats:Array<Int> = [];
	// The index of each entity's tween.
	final index = new Map<Int, Int>();

	// The buffers of the values in the column of the current table, which
	// `Track.buffers` sets: `wide0` to `wide3` for `Float` fields, and
	// `narrow0` to `narrow3` for `Single` fields.
	var wide0:Float64Buffer;
	var wide1:Float64Buffer;
	var wide2:Float64Buffer;
	var wide3:Float64Buffer;
	var narrow0:Float32Buffer;
	var narrow1:Float32Buffer;
	var narrow2:Float32Buffer;
	var narrow3:Float32Buffer;
	// The rotation that `Track.slerp` computes.
	final out:Array<Float> = [0, 0, 0, 0];

	// The table before the current one in this pass, whether it has the
	// component, and its buffers. Tweens often alternate between two
	// tables, and a column keeps its buffers for the whole pass.
	var previous:Null<Table> = null;
	var previousFound = false;
	var previousWide0:Float64Buffer;
	var previousWide1:Float64Buffer;
	var previousWide2:Float64Buffer;
	var previousWide3:Float64Buffer;
	var previousNarrow0:Float32Buffer;
	var previousNarrow1:Float32Buffer;
	var previousNarrow2:Float32Buffer;
	var previousNarrow3:Float32Buffer;

	function new(track:Track)
		this.track = track;

	/** Returns the index of the tween of `entity`, or -1. **/
	inline function find(entity:Entity):Int {
		var i = index.get((cast entity : Int));
		return i == null ? -1 : i;
	}

	/** Returns the index of the tween of `entity`, which it adds if the lane has none. **/
	function slot(entity:Entity):Int {
		var i = find(entity);
		if (i >= 0)
			return i;
		i = count++;
		entities[i] = entity;
		index.set((cast entity : Int), i);
		return i;
	}

	/** Moves each tween by `seconds`, or by one frame if it counts frames, and writes its values. **/
	function advance(world:World, seconds:Float):Void {
		previous = null;
		if (track.size == 1)
			advanceField(world, seconds);
		else
			advanceRotation(world, seconds);
	}

	function advanceField(world:World, seconds:Float):Void {
		var single = track.singles != 0;
		var table:Null<Table> = null;
		var found = false;
		var wide = wide0, narrow = narrow0;
		for (i in 0...count) {
			var entity = entities[i];
			var t = world.tableOfEntity(entity);
			if (t != table || t == null) {
				found = t != null && enter(table, found, t);
				table = t;
				wide = wide0;
				narrow = narrow0;
			}
			if (!found) {
				lose(i);
				continue;
			}
			var share = step(i, seconds);
			if (Math.isNaN(share))
				continue;
			var row = world.rowOfEntity(entity);
			if (flags[i] & STARTED == 0) {
				starts[i] = single ? narrow[row] : wide[row];
				flags[i] |= STARTED;
			}
			var value = Track.mix(starts[i], ends[i], share);
			if (single)
				narrow[row] = value;
			else
				wide[row] = value;
		}
	}

	function advanceRotation(world:World, seconds:Float):Void {
		var singles = track.singles;
		var table:Null<Table> = null;
		var found = false;
		for (i in 0...count) {
			var entity = entities[i];
			var t = world.tableOfEntity(entity);
			if (t != table || t == null) {
				found = t != null && enter(table, found, t);
				table = t;
			}
			if (!found) {
				lose(i);
				continue;
			}
			var share = step(i, seconds);
			if (Math.isNaN(share))
				continue;
			var row = world.rowOfEntity(entity);
			var at = i * 4;
			if (flags[i] & STARTED == 0) {
				starts[at] = singles & 1 != 0 ? narrow0[row] : wide0[row];
				starts[at + 1] = singles & 2 != 0 ? narrow1[row] : wide1[row];
				starts[at + 2] = singles & 4 != 0 ? narrow2[row] : wide2[row];
				starts[at + 3] = singles & 8 != 0 ? narrow3[row] : wide3[row];
				flags[i] |= STARTED;
			}
			if (share == 1)
				for (k in 0...4)
					out[k] = ends[at + k];
			else
				Track.slerp(starts, ends, at, share, out);
			if (singles & 1 != 0) narrow0[row] = out[0] else wide0[row] = out[0];
			if (singles & 2 != 0) narrow1[row] = out[1] else wide1[row] = out[1];
			if (singles & 4 != 0) narrow2[row] = out[2] else wide2[row] = out[2];
			if (singles & 8 != 0) narrow3[row] = out[3] else wide3[row] = out[3];
		}
	}

	// Sets the buffers to those of `table`, after those of `current`, and returns whether the table has the component.
	function enter(current:Null<Table>, currentFound:Bool, table:Table):Bool {
		var found:Bool;
		if (table == previous) {
			found = previousFound;
			previous = current;
			previousFound = currentFound;
			var w = wide0, n = narrow0;
			wide0 = previousWide0;
			narrow0 = previousNarrow0;
			previousWide0 = w;
			previousNarrow0 = n;
			if (track.size == 4) {
				w = wide1;
				n = narrow1;
				wide1 = previousWide1;
				narrow1 = previousNarrow1;
				previousWide1 = w;
				previousNarrow1 = n;
				w = wide2;
				n = narrow2;
				wide2 = previousWide2;
				narrow2 = previousNarrow2;
				previousWide2 = w;
				previousNarrow2 = n;
				w = wide3;
				n = narrow3;
				wide3 = previousWide3;
				narrow3 = previousNarrow3;
				previousWide3 = w;
				previousNarrow3 = n;
			}
		} else {
			previous = current;
			previousFound = currentFound;
			previousWide0 = wide0;
			previousNarrow0 = narrow0;
			previousWide1 = wide1;
			previousNarrow1 = narrow1;
			previousWide2 = wide2;
			previousNarrow2 = narrow2;
			previousWide3 = wide3;
			previousNarrow3 = narrow3;
			found = track.buffers(table, this);
		}
		return found;
	}

	inline function lose(i:Int):Void {
		flags[i] |= GONE;
		ended++;
	}

	/**
		Moves tween `i` by `seconds`, or by one frame if it counts frames, and
		returns its share, or NaN while it waits for its delay.
	**/
	inline function step(i:Int, seconds:Float):Float {
		var flag = flags[i];
		var by = flag & FRAMES != 0 ? 1.0 : seconds;
		var delay = delays[i];
		var share = Math.NaN;
		var moves = true;
		if (delay > 0) {
			if (by < delay) {
				delays[i] = delay - by;
				moves = false;
			} else {
				delays[i] = 0;
				by -= delay;
			}
		}
		if (moves) {
			var duration = durations[i];
			var t = elapsed[i] + by;
			var done = false;
			while (!done && t >= duration) {
				var repeat = repeats[i];
				if (repeat == 0)
					done = true;
				else {
					if (repeat > 0)
						repeats[i] = repeat - 1;
					t -= duration;
					if (flag & YOYO != 0)
						flag ^= BACKWARDS;
				}
			}
			var progress = done ? 1.0 : t / duration;
			if (flag & BACKWARDS != 0)
				progress = 1 - progress;
			share = eases[i].apply(progress);
			elapsed[i] = t;
			if (done) {
				flag |= DONE;
				ended++;
			}
			flags[i] = flag;
		}
		return share;
	}

	/** Removes the tweens that ended or lost their entity, and sends the events of those that ended. Returns the number removed. **/
	function settle(finished:hxn.me.Events<TweenFinished>):Int {
		ended = 0;
		var removed = 0;
		var i = 0;
		while (i < count) {
			var flag = flags[i];
			if (flag & (DONE | GONE) == 0) {
				i++;
				continue;
			}
			if (flag & GONE == 0 && flag & REPORTS != 0)
				finished.push(new TweenFinished(entities[i], track.component));
			removeAt(i);
			removed++;
		}
		return removed;
	}

	/** Moves the last tween into slot `i`. **/
	function removeAt(i:Int):Void {
		index.remove((cast entities[i] : Int));
		var last = --count;
		if (i != last) {
			var moved = entities[last];
			entities[i] = moved;
			index.set((cast moved : Int), i);
			var size = track.size;
			for (k in 0...size) {
				starts[i * size + k] = starts[last * size + k];
				ends[i * size + k] = ends[last * size + k];
			}
			flags[i] = flags[last];
			elapsed[i] = elapsed[last];
			durations[i] = durations[last];
			delays[i] = delays[last];
			eases[i] = eases[last];
			repeats[i] = repeats[last];
		}
	}
}
