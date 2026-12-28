---
name: hxnme-tween
description: Animate the components of hxnme entities with the hxnme-tween haxelib (package `hxn.me.tween`), on HashLink, Ash, hxcpp, CPPIA and wasm. Use it for an app that moves positions, scales, rotations or other Float fields of components over time, with easing curves, delays, repeats or yoyo. Use it also for a system that waits for a tween to finish, and for changes to the plugin.
---

# hxnme-tween

## Setup

List the plugin after hxnme-entities, which it requires, in the app's
`hxnme.toml`:

```toml
plugins = ["hxnme-entities", "hxnme-tween"]
```

## Tweens

Systems take `hxn.me.tween.Tweens` as a parameter. The schedule creates one
instance for all systems.

```haxe
tweens.to(gem, Transform({sx: 1.2, sy: 1.2}), 0.4, {ease: SineInOut, repeat: -1, yoyo: true});
tweens.to(door, Transform({qz: Math.sin(angle / 2), qw: Math.cos(angle / 2)}), 1, {ease: BackOut, delay: 0.5});
tweens.cancel(gem, Transform);
```

- `to(entity, Component({field: value, ...}), seconds, ?options)` starts one
  tween for each field. The value must be an object literal. Each field
  must be a `Float` or `Single`. When it starts, after its delay, a tween
  reads its starting value. A new tween of the same entity and field
  replaces the old one.
- Options, also an object literal: `ease` (a curve of `hxn.me.math.Ease`,
  written bare as `QuadOut`, `Linear` by default), `delay` (seconds),
  `repeat` (the runs after the first, -1 for no end), `yoyo` (each repeat
  runs backwards), `frames` (true to count the duration and the delay in
  frames, one step each frame, whatever the frame rate).
- `qx`, `qy`, `qz` and `qw` together are one rotation, turned along the
  shorter arc. The ones that the value leaves out are 0, and the end is
  normalized.
- `cancel(entity)` or `cancel(entity, Component)` stops tweens with no
  event. `animates(entity)` is true while a tween runs or waits. `count`
  is the number of tweens.
- If its entity is despawned or loses the component, a tween ends without
  an event.

`TweenSystems.advance` moves the tweens by `time.delta`, or one frame for
`frames: true`, in `Update`. Order
readers of tweened values with `after = hxn.me.tween.TweenSystems`. When the
tweens of one `to` call end, a `TweenFinished` event (`entity`,
`component`, the component path) goes to `Res<Events<TweenFinished>>`.

The curves are `Linear`, `ElasticOut`, `BounceOut`, and the `In`, `Out`
and `InOut` forms of five families. The families are `Quad`, `Cubic`,
`Sine`, `Expo` and `Back`. For timing
without a component, use the kernel's `hxn.me.Timer`.

## How it works

The macro in `macro/TweenMacros.hx` checks the literal against the
component. It generates one `hxn.me.tween.Track` subclass for each field,
and one for each rotation, in `hxn.me.tween.gen`. Each track only sets the
typed buffers (`Float64Buffer` or `Float32Buffer`) of its fields in a
table's column on the `Lane`. `Tweens` keeps one `Lane` for each track:
parallel arrays, with an entity-to-index map, and ended tweens replaced by
the last one. `Lane.advance` times, eases and writes every tween of the
lane in one pass of library code. It asks the track for buffers only when
the table changes, and keeps the previous table's buffers, because tweens
often alternate between two tables. With CPPIA, the library code runs in
the host and the generated tracks in the script, so the script runs once
for each table, not once for each tween. Moving the tweens allocates
nothing.

## Checks

```
cd tests/tweens && hxn check hl cpp cppia app.hxml --vm ash
cd tests && haxe tween-errors.hxml
```

`tests/tweens` runs on a host plugin with frames of an eighth of a second,
so each runtime prints the same values.

Follow the
[hxnme agent rules](https://github.com/hx-n/hxnme/blob/main/AGENTS.md) and the
[kernel skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme/SKILL.md).
