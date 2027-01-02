package hxn.me.render2d;

import hxn.text.AtlasKind;
import hxn.text.PreparedText;

import hxn.gpu.Buffer;
import hxn.me.Events;
import hxn.me.Time;
import hxn.me.math.Ease;

/**
	`Sprites` keeps sprites from frame to frame, for example the tiles and
	characters of a scene. `add` returns a handle to the new sprite, and the
	other methods take that handle. The renderer writes one of its sets of
	buffers in each frame, and uploads to that set only the parts of each field
	that changed since it last wrote the set. Each change therefore reaches
	every set in turn. Sprites that do not change cost no upload.

	Sprites with the same texture, layer, plane and clip form a group, and
	each group draws with one instanced draw. Groups draw in the order that
	their first sprites were added, and before the contents of `Draw` in the
	same frame. The sprites of one group draw in the order that they were
	added. `remove` changes that order, because it moves the last sprite of
	the group into the place of the removed sprite.

	`tween` moves a sprite to new values on the GPU. The store uploads the
	tween once, and the shader computes the values of each frame, so a sprite
	that tweens costs no upload in the frames that follow. When a tween ends,
	`SpriteSystems` writes its end values into the store and sends a
	`SpriteTweenFinished` event.
**/
class Sprites {
	/** `layer` sets the layer bits of the sprites added next. Cameras show the layers in their `layers`. **/
	public var layer = 1;

	/** `plane` sets the plane of the sprites added next. Null selects the XY plane of the world. **/
	public var plane:Null<Plane>;

	/** `clip` sets the clip of the sprites added next. Null sets no clip. **/
	public var clip:Null<Clip>;

	/** `length` gives the number of sprites. **/
	public var length(default, null) = 0;

	/** `uploaded` gives the number of bytes that the renderer uploaded for sprites in the last frame. **/
	public var uploaded(default, null) = 0;

	@:allow(hxn.me.render2d) final groups:Array<SpriteGroup> = [];

	// Holds the buffers of removed texts, which the renderer retires.
	@:allow(hxn.me.render2d) final dropped:Array<Buffer> = [];

	// Holds the texts in the store, in the order they were added.
	@:allow(hxn.me.render2d) final texts:Array<TextEntry> = [];

	// `slotGroup` holds the group of each slot, or null when the slot is free or holds a text. `slotIndex` holds the slot's index in its group.
	final slotGroup:Array<Null<SpriteGroup>> = [];
	// Holds the text entry of each slot that contains a text.
	final slotText:Array<Null<TextEntry>> = [];
	// For each slot of a region with a shadow, these hold the shadow's slot or -1, its style, and the region.
	final slotShadow:Array<Int> = [];
	final slotStyle:Array<Null<Shadow>> = [];
	final slotRegion:Array<Null<Region>> = [];
	final slotIndex:Array<Int> = [];
	final slotGeneration:Array<Int> = [];
	final free:Array<Int> = [];

	// The clock of the app, which `RenderPlugin` gives the store. Before it does, the clock reads 0.
	@:allow(hxn.me.render2d) var time:Null<Time>;

	// For each tween that runs: the slot of its sprite or text, when it ends in
	// seconds or frames (infinity for no end), whether it counts frames, and its
	// progress at its end. `slotTween` holds the tween of each slot, or -1.
	final tweenSlots:Array<Int> = [];
	final tweenEnds:Array<Float> = [];
	final tweenFrames:Array<Bool> = [];
	final tweenLast:Array<Float> = [];
	final slotTween:Array<Int> = [];
	// Holds the end of a shadow's tween while `tween` writes it.
	final scratch = new Instances(1);

	/** `tweens` gives the number of tweens that run or wait for their delay. **/
	public var tweens(get, never):Int;

	inline function get_tweens():Int
		return tweenSlots.length;

	public function new() {}

	// Tweens change what shows, and not the state of the app. So fixed steps can start and stop
	// them, and the two functions that read the time declare no effect. An inline call would
	// lose that.

	/** Returns the seconds of the app, which the tweens count. **/
	@:hxnme.effects()
	public function seconds():Float
		return time == null ? 0 : time.elapsed;

	/** Returns the frames of the app, which the tweens with `frames` count. **/
	@:hxnme.effects()
	public function frames():Float
		return time == null ? 0 : time.frame;

	/**
		Adds `texture` stretched over the rectangle at `x`, `y`, multiplied by
		`color` and `alpha`, and returns its handle. `angle` turns it in radians
		about its center. `u0`, `v0`, `u1`, `v1` select part of the texture,
		from 0 to 1.
	**/
	public function add(texture:Texture, x:Float, y:Float, width:Float, height:Float, color = 0xFFFFFF, alpha = 1.0, angle = 0.0, u0 = 0.0, v0 = 0.0,
			u1 = 1.0, v1 = 1.0):Sprite {
		var group = groupFor(texture);
		var instances = group.instances;
		// Instances start with every field zero, and shape kind 0 is a sprite.
		var i = instances.add();
		instances.set(Instances.RECT, i, x, y, width, height);
		instances.set(Instances.UV, i, u0, v0, u1, v1);
		setTint(instances, i, color, alpha);
		instances.set(Instances.XFORM, i, Math.cos(angle), Math.sin(angle), 0.5, 0.5);
		for (field in 0...Instances.FIELDS)
			group.changed(field, i);
		var slot = take();
		slotGroup[slot] = group;
		slotIndex[slot] = i;
		group.slots[i] = slot;
		return new Sprite(slot, slotGeneration[slot]);
	}

	/**
		Adds `region` of an atlas with its pivot at `x`, `y`, and returns its
		handle. It is the region's size in texture pixels unless `width` and
		`height` are given. `move`, `xOf` and `yOf` then use the pivot. With a
		`shadow`, the sprite casts it: `move`, `resize` and `remove` move,
		size and remove the shadow with the sprite, and the shadow does not
		turn. Shadows draw before the sprites of their layer.
	**/
	public function addRegion(region:Region, x:Float, y:Float, ?shadow:Shadow, ?width:Float, ?height:Float, color = 0xFFFFFF, alpha = 1.0,
			angle = 0.0):Sprite {
		var w = width != null ? width : region.width, h = height != null ? height : region.height;
		var shadowSlot = -1;
		if (shadow != null) {
			// The shadow is an instance of its own in a group of shadows, which draws before the other groups.
			var group = groupFor(region.texture, true);
			var at = group.instances.add();
			Draw.silhouette(group.instances, at, region, x, y, w, h, shadow.offsetX, shadow.offsetY, shadow.blur, shadow.color, shadow.alpha,
				shadow.squash);
			for (field in 0...Instances.FIELDS)
				group.changed(field, at);
			shadowSlot = take();
			// Shadows do not count as sprites.
			length--;
			slotGroup[shadowSlot] = group;
			slotIndex[shadowSlot] = at;
			group.slots[at] = shadowSlot;
		}
		var sprite = add(region.texture, x, y, w, h, color, alpha, angle, region.u0, region.v0, region.u1, region.v1);
		slotShadow[sprite.slot] = shadowSlot;
		slotStyle[sprite.slot] = shadow;
		slotRegion[sprite.slot] = region;
		// Places the sprite by its pivot, as `Draw.region` does.
		var group = slotGroup[sprite.slot];
		var i = slotIndex[sprite.slot];
		group.instances.set(Instances.XFORM, i, Math.cos(angle), Math.sin(angle), region.pivotX, region.pivotY);
		group.instances.set(Instances.RADIUS, i, 0, 0, 0, 1);
		return sprite;
	}

	/**
		Adds `text` in `color` and `alpha`, with the corner of its box that has
		the smaller coordinates at `x`, `y`, and returns its handle. `angle`
		turns it in radians about the center of the box. The store keeps the
		text's glyph instances from frame to frame. It writes and uploads them
		again only after the text moves, turns or changes color, or lays itself
		out again. `move`, `turn`, `tint`, `xOf`, `yOf`, `exists` and `remove`
		take the handle.
	**/
	public function addText(text:Text, x:Float, y:Float, color = 0xFFFFFF, alpha = 1.0, angle = 0.0):Sprite {
		var entry = new TextEntry(text, x, y, color, alpha, angle, layer, plane, clip);
		texts.push(entry);
		var slot = take();
		slotText[slot] = entry;
		return new Sprite(slot, slotGeneration[slot]);
	}

	// Returns a free slot for a new sprite or text.
	function take():Int {
		var slot = free.length > 0 ? free.pop() : slotGroup.length;
		slotGroup[slot] = null;
		slotTween[slot] = -1;
		slotText[slot] = null;
		slotShadow[slot] = -1;
		slotStyle[slot] = null;
		slotRegion[slot] = null;
		if (slotGeneration.length <= slot)
			slotGeneration[slot] = 0;
		length++;
		return slot;
	}

	/** Removes `sprite`. Its handle and every copy of it become invalid. **/
	public function remove(sprite:Sprite):Void {
		var slot = slotOf(sprite);
		if (slotTween[slot] >= 0)
			forget(slotTween[slot]);
		var shadow = slotShadow[slot];
		if (shadow >= 0) {
			slotShadow[slot] = -1;
			length++;
			remove(new Sprite(shadow, slotGeneration[shadow]));
		}
		var entry = slotText[slot];
		if (entry != null) {
			texts.remove(entry);
			for (group in entry.groups) {
				groups.remove(group);
				for (own in group.buffers)
					for (b in own)
						dropped.push(b);
			}
			slotText[slot] = null;
			release(slot);
			return;
		}
		var group = slotGroup[slot];
		var i = slotIndex[slot];
		var last = group.instances.length - 1;
		if (i != last) {
			group.instances.copy(last, i);
			var moved = group.slots[last];
			group.slots[i] = moved;
			slotIndex[moved] = i;
			for (field in 0...Instances.FIELDS)
				group.changed(field, i);
		}
		group.instances.pop();
		group.slots.pop();
		slotGroup[slot] = null;
		release(slot);
	}

	function release(slot:Int):Void {
		slotGeneration[slot] = (slotGeneration[slot] + 1) & Sprite.GENERATIONS;
		free.push(slot);
		length--;
	}

	/** Returns whether `sprite` is still in the store. **/
	public function exists(sprite:Sprite):Bool {
		var slot = sprite.slot;
		return slot < slotGroup.length && (slotGroup[slot] != null || slotText[slot] != null) && slotGeneration[slot] == sprite.generation;
	}

	/** Moves `sprite` so that its corner with the smaller coordinates is at `x`, `y`. **/
	public function move(sprite:Sprite, x:Float, y:Float):Void {
		halt(slotOf(sprite));
		var entry = textOf(sprite);
		if (entry != null) {
			entry.x = x;
			entry.y = y;
			entry.stale = true;
			return;
		}
		pair(sprite, Instances.RECT, 0, x, y);
		var shadow = slotShadow[sprite.slot];
		if (shadow >= 0) {
			var style = slotStyle[sprite.slot];
			moveSlot(shadow, x + style.offsetX, y + style.offsetY);
		}
	}

	function moveSlot(slot:Int, x:Float, y:Float):Void {
		var group = slotGroup[slot];
		group.instances.setPair(Instances.RECT, slotIndex[slot], 0, x, y);
		group.changed(Instances.RECT, slotIndex[slot]);
	}

	/** Sets the width and height of `sprite`. **/
	public function resize(sprite:Sprite, width:Float, height:Float):Void {
		if (textOf(sprite) != null)
			throw "a text takes its size from its layout";
		halt(slotOf(sprite));
		pair(sprite, Instances.RECT, 2, width, height);
		var shadow = slotShadow[sprite.slot];
		if (shadow >= 0) {
			var style = slotStyle[sprite.slot], group = slotGroup[shadow], at = slotIndex[shadow];
			Draw.silhouette(group.instances, at, slotRegion[sprite.slot], xOf(sprite), yOf(sprite), width, height, style.offsetX, style.offsetY,
				style.blur, style.color, style.alpha, style.squash);
			for (field in 0...Instances.FIELDS)
				group.changed(field, at);
		}
	}

	/** Turns `sprite` to `angle` radians about its center. **/
	public function turn(sprite:Sprite, angle:Float):Void {
		halt(slotOf(sprite));
		var entry = textOf(sprite);
		if (entry != null) {
			entry.angle = angle;
			entry.stale = true;
		} else
			pair(sprite, Instances.XFORM, 0, Math.cos(angle), Math.sin(angle));
	}

	/** Sets the color (0xRRGGBB) and alpha that multiply `sprite`'s texture. **/
	public function tint(sprite:Sprite, color:Int, alpha = 1.0):Void {
		halt(slotOf(sprite));
		var entry = textOf(sprite);
		if (entry != null) {
			entry.color = color;
			entry.alpha = alpha;
			entry.stale = true;
			return;
		}
		var slot = slotOf(sprite);
		var group = slotGroup[slot];
		setTint(group.instances, slotIndex[slot], color, alpha);
		group.changed(Instances.COLOR, slotIndex[slot]);
	}

	/** Selects the part of the texture that `sprite` shows, from 0 to 1. **/
	public function region(sprite:Sprite, u0:Float, v0:Float, u1:Float, v1:Float):Void {
		if (textOf(sprite) != null)
			throw "a text takes its texture coordinates from its atlas";
		var slot = slotOf(sprite);
		var group = slotGroup[slot];
		group.instances.set(Instances.UV, slotIndex[slot], u0, v0, u1, v1);
		group.changed(Instances.UV, slotIndex[slot]);
	}

	/** Returns the x coordinate of `sprite`'s corner with the smaller coordinates, as it shows now. **/
	public function xOf(sprite:Sprite):Float {
		var entry = textOf(sprite);
		if (entry != null)
			return entry.mode > 0 ? Shares.mix(entry.x, entry.endX, entry.share(now(entry.mode))) : entry.x;
		return shown(slotOf(sprite), 0);
	}

	/** Returns the y coordinate of `sprite`'s corner with the smaller coordinates, as it shows now. **/
	public function yOf(sprite:Sprite):Float {
		var entry = textOf(sprite);
		if (entry != null)
			return entry.mode > 0 ? Shares.mix(entry.y, entry.endY, entry.share(now(entry.mode))) : entry.y;
		return shown(slotOf(sprite), 1);
	}

	/** Returns the width of `sprite`, as it shows now. Texts have the width of their layout. **/
	public function widthOf(sprite:Sprite):Float {
		var entry = textOf(sprite);
		return entry != null ? entry.text.layout().width : shown(slotOf(sprite), 2);
	}

	/** Returns the height of `sprite`, as it shows now. Texts have the height of their layout. **/
	public function heightOf(sprite:Sprite):Float {
		var entry = textOf(sprite);
		return entry != null ? entry.text.layout().height : shown(slotOf(sprite), 3);
	}

	/** Returns whether a tween moves `sprite` or waits for its delay. **/
	public function tweening(sprite:Sprite):Bool
		return slotTween[slotOf(sprite)] >= 0;

	/**
		Moves `sprite` to the values that `to` gives, such as `{x: 100, alpha:
		0}`, in `duration` seconds, on the GPU. `options` gives the curve, a
		delay, repeats, a yoyo, and whether the duration counts frames. Each
		new tween of a sprite replaces its tween, and `move`, `resize`, `turn`
		and `tint` stop it where it is. Sprites with a shadow move and size
		their shadow with them. Texts tween their place, color and alpha.
	**/
	public function tween(sprite:Sprite, to:SpriteTween, duration:Float, ?options:SpriteTweenOptions):Void {
		var slot = slotOf(sprite);
		var ease = options != null && options.ease != null ? options.ease : Ease.Linear;
		var delay:Float = options != null && options.delay != null ? options.delay : 0.0;
		var repeat:Int = options != null && options.repeat != null ? options.repeat : 0;
		var yoyo = options != null && options.yoyo == true;
		var inFrames = options != null && options.frames == true;
		if (!(duration >= 0))
			throw 'a tween needs a duration of 0 or more, not $duration';
		if (repeat != 0 && !(duration > 0))
			throw 'a tween that repeats needs a duration above 0, not $duration';
		if (!(delay >= 0))
			throw 'a tween needs a delay of 0 or more, not $delay';
		if (repeat < -1)
			throw 'a tween repeats -1 times for no end, 0 or more times, not $repeat';
		var entry = slotText[slot];
		if (entry != null && (to.width != null || to.height != null || to.turn != null))
			throw "a text tweens only x, y, color and alpha";
		halt(slot);
		var start = (inFrames ? frames() : seconds()) + delay;
		var mode:Float = (cast ease : Int) + 32 * (1 | (inFrames ? 2 : 0) | (yoyo ? 4 : 0) | (repeat != 0 ? 8 : 0));
		if (entry != null) {
			entry.endX = to.x != null ? to.x : entry.x;
			entry.endY = to.y != null ? to.y : entry.y;
			entry.endColor = to.color != null ? to.color : entry.color;
			entry.endAlpha = to.alpha != null ? to.alpha : entry.alpha;
			entry.start = start;
			entry.duration = duration;
			entry.mode = mode;
			entry.stale = true;
		} else {
			var group = slotGroup[slot], i = slotIndex[slot], instances = group.instances;
			var x:Float = to.x != null ? to.x : instances.get(Instances.RECT, i, 0);
			var y:Float = to.y != null ? to.y : instances.get(Instances.RECT, i, 1);
			var width:Float = to.width != null ? to.width : instances.get(Instances.RECT, i, 2);
			var height:Float = to.height != null ? to.height : instances.get(Instances.RECT, i, 3);
			instances.set(Instances.MOTION, i, x, y, width, height);
			var color = to.color;
			instances.set(Instances.FADE, i, color != null ? ((color >> 16) & 0xFF) / 255 : instances.get(Instances.COLOR, i, 0),
				color != null ? ((color >> 8) & 0xFF) / 255 : instances.get(Instances.COLOR, i, 1),
				color != null ? (color & 0xFF) / 255 : instances.get(Instances.COLOR, i, 2),
				to.alpha != null ? to.alpha : instances.get(Instances.COLOR, i, 3));
			instances.set(Instances.TIMING, i, start, duration, mode, to.turn != null ? to.turn : 0);
			group.changed(Instances.TWEEN, i);
			var shadow = slotShadow[slot];
			if (shadow >= 0) {
				// The shadow's quad at the end comes from the sprite's place and size at the end.
				var style = slotStyle[slot], shadows = slotGroup[shadow], at = slotIndex[shadow];
				scratch.clear();
				scratch.add();
				Draw.silhouette(scratch, 0, slotRegion[slot], x, y, width, height, style.offsetX, style.offsetY, style.blur, style.color, style.alpha,
					style.squash);
				shadows.instances.set(Instances.MOTION, at, scratch.get(Instances.RECT, 0, 0), scratch.get(Instances.RECT, 0, 1),
					scratch.get(Instances.RECT, 0, 2), scratch.get(Instances.RECT, 0, 3));
				shadows.instances.set(Instances.FADE, at, shadows.instances.get(Instances.COLOR, at, 0), shadows.instances.get(Instances.COLOR, at, 1),
					shadows.instances.get(Instances.COLOR, at, 2), shadows.instances.get(Instances.COLOR, at, 3));
				shadows.instances.set(Instances.TIMING, at, start, duration, mode, 0);
				shadows.changed(Instances.TWEEN, at);
			}
		}
		slotTween[slot] = tweenSlots.length;
		tweenSlots.push(slot);
		tweenEnds.push(repeat < 0 ? Math.POSITIVE_INFINITY : start + duration * (repeat + 1));
		tweenFrames.push(inFrames);
		// Each yoyo that runs an even number of times ends where it started.
		tweenLast.push(yoyo && repeat % 2 == 1 ? 0 : 1);
	}

	/** Ends the tweens that reached their values, and sends their events. `SpriteSystems` calls it once a frame. **/
	@:allow(hxn.me.render2d) function settle(finished:Events<SpriteTweenFinished>):Void {
		var k = 0, frame = frames(), second = seconds();
		while (k < tweenSlots.length) {
			if ((tweenFrames[k] ? frame : second) < tweenEnds[k]) {
				k++;
				continue;
			}
			var slot = tweenSlots[k];
			halt(slot, true);
			finished.push(new SpriteTweenFinished(new Sprite(slot, slotGeneration[slot])));
		}
	}

	// Returns the time that the tween of `mode` counts: frames or seconds.
	inline function now(mode:Float):Float
		return (Std.int(mode) >> 5) & 2 != 0 ? frames() : seconds();

	// Returns value `at` of the rectangle of the sprite in `slot`, as it shows now.
	function shown(slot:Int, at:Int):Float {
		var group = slotGroup[slot], i = slotIndex[slot], instances = group.instances;
		var from = instances.get(Instances.RECT, i, at);
		if (slotTween[slot] < 0)
			return from;
		return Shares.mix(from, instances.get(Instances.MOTION, i, at), shareOf(instances, i));
	}

	// Returns the share of the tween of instance `i` now.
	function shareOf(instances:Instances, i:Int):Float {
		var mode = instances.get(Instances.TIMING, i, 2);
		return Shares.share(instances.get(Instances.TIMING, i, 0), instances.get(Instances.TIMING, i, 1), mode, now(mode));
	}

	// Stops the tween of `slot` at the values that it shows now, or at its end values when `ended` is true.
	function halt(slot:Int, ended = false):Void {
		var k = slotTween[slot];
		if (k < 0)
			return;
		var last = tweenLast[k];
		forget(k);
		var entry = slotText[slot];
		if (entry != null) {
			var share = ended ? Shares.ease(entry.mode, last) : entry.share(now(entry.mode));
			entry.x = Shares.mix(entry.x, entry.endX, share);
			entry.y = Shares.mix(entry.y, entry.endY, share);
			entry.color = Shares.mixColor(entry.color, entry.endColor, share);
			entry.alpha = Shares.mix(entry.alpha, entry.endAlpha, share);
			entry.mode = 0;
			entry.stale = true;
			return;
		}
		var group = slotGroup[slot], i = slotIndex[slot], instances = group.instances;
		var mode = instances.get(Instances.TIMING, i, 2);
		var share = ended ? Shares.ease(mode, last) : shareOf(instances, i);
		var rect = [for (at in 0...4) Shares.mix(instances.get(Instances.RECT, i, at), instances.get(Instances.MOTION, i, at), share)];
		var color = [for (at in 0...4) Shares.mix(instances.get(Instances.COLOR, i, at), instances.get(Instances.FADE, i, at), share)];
		var angle = Math.atan2(instances.get(Instances.XFORM, i, 1), instances.get(Instances.XFORM, i, 0)) + instances.get(Instances.TIMING, i, 3) * share;
		instances.set(Instances.RECT, i, rect[0], rect[1], rect[2], rect[3]);
		instances.set(Instances.COLOR, i, color[0], color[1], color[2], color[3]);
		instances.setPair(Instances.XFORM, i, 0, Math.cos(angle), Math.sin(angle));
		instances.set(Instances.TIMING, i, 0, 0, 0, 0);
		group.changed(Instances.RECT, i);
		group.changed(Instances.COLOR, i);
		group.changed(Instances.XFORM, i);
		group.changed(Instances.TWEEN, i);
		var shadow = slotShadow[slot];
		if (shadow >= 0) {
			var style = slotStyle[slot], shadows = slotGroup[shadow], at = slotIndex[shadow];
			Draw.silhouette(shadows.instances, at, slotRegion[slot], rect[0], rect[1], rect[2], rect[3], style.offsetX, style.offsetY, style.blur,
				style.color, style.alpha, style.squash);
			shadows.instances.set(Instances.TIMING, at, 0, 0, 0, 0);
			for (field in 0...Instances.FIELDS)
				shadows.changed(field, at);
		}
	}

	// Removes tween `k` from the tweens that run, and moves the last one into its place.
	function forget(k:Int):Void {
		slotTween[tweenSlots[k]] = -1;
		var last = tweenSlots.length - 1;
		if (k != last) {
			tweenSlots[k] = tweenSlots[last];
			tweenEnds[k] = tweenEnds[last];
			tweenFrames[k] = tweenFrames[last];
			tweenLast[k] = tweenLast[last];
			slotTween[tweenSlots[k]] = k;
		}
		tweenSlots.pop();
		tweenEnds.pop();
		tweenFrames.pop();
		tweenLast.pop();
	}

	function pair(sprite:Sprite, field:Int, at:Int, a:Float, b:Float):Void {
		var slot = slotOf(sprite);
		var group = slotGroup[slot];
		group.instances.setPair(field, slotIndex[slot], at, a, b);
		group.changed(field, slotIndex[slot]);
	}

	// Returns the entry of `sprite` if it is a text, or null if it is a sprite.
	function textOf(sprite:Sprite):Null<TextEntry>
		return slotText[slotOf(sprite)];

	function slotOf(sprite:Sprite):Int {
		if (!exists(sprite))
			throw "the sprite was removed";
		return sprite.slot;
	}

	function groupFor(texture:Texture, shadows = false):SpriteGroup {
		for (group in groups)
			if (group.texture == texture && group.layer == layer && group.plane == plane && group.clip == clip && group.shadows == shadows)
				return group;
		var group = new SpriteGroup(texture, layer, plane, clip, shadows);
		groups.push(group);
		return group;
	}

	@:allow(hxn.me.render2d) function count(bytes:Int):Void
		uploaded = bytes;

	/** Writes the glyph instances of each text that moved, changed or was laid out again, and the sprites of regions that changed, before the renderer uploads them. **/
	@:allow(hxn.me.render2d) function refresh():Void {
		for (entry in texts)
			entry.refresh(groups, ends);
		var changed = false;
		for (group in groups)
			if (group.regionChanges != group.texture.regionChanges) {
				group.regionChanges = group.texture.regionChanges;
				changed = true;
			}
		if (changed)
			refreshRegions();
	}

	// Writes the part of the texture and the pivot of each sprite of a region again. The sprites keep their size and place.
	function refreshRegions():Void
		for (slot in 0...slotGroup.length) {
			var region = slotRegion[slot], group = slotGroup[slot], i = slotIndex[slot];
			if (region == null || group == null)
				continue;
			group.instances.set(Instances.UV, i, region.u0, region.v0, region.u1, region.v1);
			group.instances.setPair(Instances.XFORM, i, 2, region.pivotX, region.pivotY);
			group.changed(Instances.UV, i);
			group.changed(Instances.XFORM, i);
			var sprite = new Sprite(slot, slotGeneration[slot]);
			if (slotShadow[slot] >= 0)
				resize(sprite, group.instances.get(Instances.RECT, i, 2), group.instances.get(Instances.RECT, i, 3));
		}

	// Holds the glyphs of one text at the end of its tween, while the text writes its instances.
	final ends = new Instances(16);

	static inline function setTint(instances:Instances, i:Int, color:Int, alpha:Float):Void
		instances.set(Instances.COLOR, i, ((color >> 16) & 0xFF) / 255, ((color >> 8) & 0xFF) / 255, (color & 0xFF) / 255, alpha);
}

/**
	Each group holds the sprites of one texture, layer, plane and clip, and the
	range of each field that changed since the renderer last uploaded it.
**/
@:allow(hxn.me.render2d)
class SpriteGroup {
	// The group of a text follows its atlas, whose texture changes when the atlas grows.
	var texture:Texture;
	final layer:Int;
	final plane:Null<Plane>;
	final clip:Null<Clip>;
	// Is true when the group holds shadows, which draw before the other groups.
	final shadows:Bool;
	final instances = new Instances(64);

	// Holds the count of region changes of the texture when the sprites last took their regions.
	var regionChanges:Int;

	// Holds the slot of the sprite at each index.
	final slots:Array<Int> = [];

	// For each set of the renderer's buffers and each field, `low` holds the first
	// index that changed since the renderer last uploaded that set, and `high` holds
	// one past the last.
	final low = [for (_ in 0...Renderer.SETS) [for (_ in 0...Instances.FIELDS) 0]];
	final high = [for (_ in 0...Renderer.SETS) [for (_ in 0...Instances.FIELDS) 0]];

	// For each set, these hold the vertex buffers of the fields and the number of instances they hold.
	final buffers:Array<Array<Buffer>> = [for (_ in 0...Renderer.SETS) []];
	final capacities = [for (_ in 0...Renderer.SETS) 0];

	function new(texture:Texture, layer:Int, plane:Null<Plane>, clip:Null<Clip>, shadows = false) {
		this.shadows = shadows;
		this.texture = texture;
		regionChanges = texture.regionChanges;
		this.layer = layer;
		this.plane = plane;
		this.clip = clip;
	}

	// Marks `index` of `field` as changed in every set, so each set uploads it in turn.
	function changed(field:Int, index:Int):Void
		for (set in 0...Renderer.SETS) {
			var low = low[set], high = high[set];
			if (low[field] >= high[field]) {
				low[field] = index;
				high[field] = index + 1;
			} else {
				if (index < low[field])
					low[field] = index;
				if (index >= high[field])
					high[field] = index + 1;
			}
		}

	// Clears the changed ranges of `set` after the renderer uploads it.
	function settle(set:Int):Void
		for (field in 0...Instances.FIELDS)
			low[set][field] = high[set][field] = 0;
}

/**
	Each text entry holds one text of the store, where it is placed, and a
	sprite group of its glyphs for each atlas that they come from.
**/
@:allow(hxn.me.render2d)
private class TextEntry {
	final text:Text;
	var x:Float;
	var y:Float;
	var color:Int;
	var alpha:Float;
	var angle:Float;
	final layer:Int;
	final plane:Null<Plane>;
	final clip:Null<Clip>;

	// Holds the groups of the coverage and color atlases. Each group is made when the text first has glyphs in its atlas.
	final groups:Array<SpriteGroup> = [];
	final kinds:Array<AtlasKind> = [];

	// Is true after a change that the glyph instances do not show yet.
	var stale = true;

	// The tween of the text: where and in which color it ends, and its timing
	// as `Instances.TIMING` holds it. The mode 0 is no tween.
	var endX = 0.0;
	var endY = 0.0;
	var endColor = 0;
	var endAlpha = 0.0;
	var start = 0.0;
	var duration = 0.0;
	var mode = 0.0;

	// Holds the layout that the glyph instances show.
	var shown:Null<PreparedText>;

	function new(text:Text, x:Float, y:Float, color:Int, alpha:Float, angle:Float, layer:Int, plane:Null<Plane>, clip:Null<Clip>) {
		this.text = text;
		this.x = x;
		this.y = y;
		this.color = color;
		this.alpha = alpha;
		this.angle = angle;
		this.layer = layer;
		this.plane = plane;
		this.clip = clip;
	}

	// Writes the glyph instances again if the text changed or was laid out again, and keeps each group on its atlas's current texture. Overwrites `ends`.
	function refresh(store:Array<SpriteGroup>, ends:Instances):Void {
		var laid = text.layout();
		if (stale || laid != shown) {
			stale = false;
			shown = laid;
			for (kind in [AtlasKind.Coverage, AtlasKind.Color]) {
				var k = kinds.indexOf(kind);
				if (k < 0) {
					var atlas = text.atlas(kind);
					if (atlas == null || !uses(laid, kind))
						continue;
					var group = new SpriteGroup(atlas, layer, plane, clip);
					store.push(group);
					groups.push(group);
					kinds.push(kind);
					k = groups.length - 1;
				}
				var group = groups[k];
				group.instances.clear();
				text.write(group.instances, x, y, color, alpha, angle, kind, ignore);
				var n = group.instances.length;
				if (mode > 0) {
					// Each glyph moves to its place in the text at the end, and to its color there.
					ends.clear();
					text.write(ends, endX, endY, endColor, endAlpha, angle, kind, ignore);
					var at = group.instances;
					for (g in 0...n) {
						at.set(Instances.MOTION, g, ends.get(Instances.RECT, g, 0), ends.get(Instances.RECT, g, 1), ends.get(Instances.RECT, g, 2),
							ends.get(Instances.RECT, g, 3));
						at.set(Instances.FADE, g, ends.get(Instances.COLOR, g, 0), ends.get(Instances.COLOR, g, 1), ends.get(Instances.COLOR, g, 2),
							ends.get(Instances.COLOR, g, 3));
						at.set(Instances.TIMING, g, start, duration, mode, 0);
					}
				}
				if (n > 0)
					for (field in 0...Instances.FIELDS) {
						group.changed(field, 0);
						group.changed(field, n - 1);
					}
			}
		}
		for (k in 0...groups.length) {
			var atlas = text.atlas(kinds[k]);
			if (atlas != null)
				groups[k].texture = atlas;
		}
	}

	// Returns the share of the text's tween at `now`.
	function share(now:Float):Float
		return Shares.share(start, duration, mode, now);

	static function uses(laid:PreparedText, kind:AtlasKind):Bool {
		for (glyph in laid.glyphs)
			if (glyph.kind == kind)
				return true;
		return false;
	}

	static function ignore(_:Texture, _:Int):Void {}
}
