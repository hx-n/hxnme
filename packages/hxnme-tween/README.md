# hxnme-tween

hxnme-tween animates the components of your hxnme entities. A tween moves
fields of a component to new values over a number of seconds or frames,
such as the position or the scale in a `Transform`. Each tween follows an easing curve.
Tweens can wait before they start, repeat, and run back and forth.

## Setup

Add the plugin to the `hxnme.toml` colocated with your app's program file.
It needs [hxnme-entities](../hxnme-entities/README.md).

```toml
plugins = ["hxnme-entities", "hxnme-tween"]
```

Import the plugin's types from `hxn.me.tween`, and the curves from
`hxn.me.math.Ease`.

## Tweens

Systems take `Tweens` as a parameter. `to` gives an entity, the component
with the values to move to, the duration in seconds, and options:

```haxe
import hxn.me.entities.Commands;
import hxn.me.entities.Transform;
import hxn.me.tween.Tweens;

class Gems {
	@:system(Start)
	static function spawn(commands:Commands, tweens:Tweens) {
		var gem = commands.spawn(Transform({x: 100, y: 40}), Gem({value: 1}));
		tweens.to(gem, Transform({sx: 1.2, sy: 1.2}), 0.4, {ease: SineInOut, repeat: -1, yoyo: true});
	}
}
```

Each field that the value gives is a tween. When a tween starts, it reads
the value of its field, and moves the field from that value. It animates
fields of type `Float` or `Single`. A new tween of a field replaces the tween that animates
that field. The `Tweens` instance is the same in every system. It keeps the
tweens of each field together in arrays, and each frame moves them in one
pass over the field's column, so the tweens allocate nothing as they move.

| Option | What it does |
|---|---|
| `ease` | The curve of the tween, such as `QuadOut`. `Linear` by default. |
| `delay` | The seconds before the tween starts. 0 by default. |
| `repeat` | The number of times that the tween runs again after the first time, or -1 to repeat with no end. 0 by default. |
| `yoyo` | True to run each repeat in the other direction. False by default. |
| `frames` | True to count the duration and the delay in frames instead of seconds. False by default. |

`hxn.me.math.Ease` has these curves:

- `Linear`, which moves at the same speed from start to end.
- `QuadIn`, `QuadOut` and `QuadInOut`.
- `CubicIn`, `CubicOut` and `CubicInOut`.
- `SineIn`, `SineOut` and `SineInOut`.
- `ExpoIn`, `ExpoOut` and `ExpoInOut`.
- `BackIn`, `BackOut` and `BackInOut`, which go past their ends.
- `ElasticOut`, which swings around the end, and `BounceOut`, which bounces
  at the end.

Each `In` curve starts slowly, and each `Out` curve ends slowly. Each
`InOut` curve does both.

## Rotations

Some components hold a rotation as a unit quaternion in the fields `qx`,
`qy`, `qz` and `qw`, such as `Transform`. A tween that gives any of these
fields turns the rotation along the shorter arc. So the fields hold a
rotation at each step. The fields that the value leaves out are 0. For a 2D
turn by `angle` radians, give `qz` and `qw`:

```haxe
tweens.to(door, Transform({qz: Math.sin(angle / 2), qw: Math.cos(angle / 2)}), 1, {ease: SineInOut});
```

## Ending and cancelling

When the tweens of one `to` call reach their values for the last time, a
`TweenFinished` event gives the entity and the component. Systems read the
events with `Res<Events<TweenFinished>>`:

```haxe
import hxn.me.Events;
import hxn.me.Res;
import hxn.me.tween.TweenFinished;

@:system(Update, after = hxn.me.tween.TweenSystems)
static function opened(finished:Res<Events<TweenFinished>>) {
	for (e in finished)
		trace('${e.entity} finished its ${e.component} tween');
}
```

`tweens.cancel(entity)` stops the tweens of an entity, and
`tweens.cancel(entity, Transform)` stops only the tweens of one component.
The fields keep the values that they have, and no event is sent. If its entity
is despawned or loses the component, a tween also ends without an event. `tweens.animates(entity)` returns true while a tween of the
entity runs or waits for its delay.

## The frame

`TweenSystems` moves each tween by the seconds of the frame, at the start of
`Update`. Each tween with `frames: true` moves by one frame in each frame,
whatever the frame rate. Its steps are the same on every device, which
suits replays, and animations drawn for a fixed frame rate:

```haxe
tweens.to(coin, Transform({y: 40}), 12, {ease: BounceOut, frames: true});
```

 Systems that read tweened values or `TweenFinished` events in
`Update` run after it, with `after = hxn.me.tween.TweenSystems`. A system
that calls `to` before `TweenSystems` in a frame starts the tween in that
frame.

## Tweens of sprites on the GPU

The sprites of [hxnme-2d](../hxnme-2d/README.md#tweens) tween on the GPU
with `sprites.tween`, with the same curves and options. The shader computes
their values in each frame, so they cost no upload. Use them when only the
look of a sprite changes and no system reads its values while it moves.

## Timers

For timing without a component, such as a spawn every few seconds, use the
kernel's `hxn.me.Timer`. The [systems guide](../hxnme/docs/systems.md#timers)
describes it.

## Compile errors

The compiler rejects these cases.

- The value of `to` is not a component with an object literal, such as
  `Transform({x: 10})`, or the literal gives no field.
- The literal gives a field that the component lacks, or a field that is
  not a `Float` or `Single`.
- The options are not an object literal, give an option that does not
  exist, or give a curve that `Ease` does not have.

## Checks

```
cd tests/tweens && hxn check hl cpp cppia app.hxml
cd tests && haxe tween-errors.hxml
```

The first check runs tweens on a host of fixed frames, and prints the
values of each frame. The second compiles apps with wrong tweens, and makes
sure that each compile fails with its error.
