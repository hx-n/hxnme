# hxnme-entities

hxnme-entities is hxnme's archetype ECS. It generates component storage
and typed queries at compile time. Structural changes are queued and
applied in order after each system returns.

## Setup

Add the plugin to the `hxnme.toml` next to your app's program file.

```toml
plugins = ["hxnme-entities"]
```

Import the ECS types from `hxn.me.entities`.

## Components

Define a component as a structure typedef with `@:component`. An empty
component like `Frozen` acts as a tag.

```haxe
@:component typedef Position = {x:Float, y:Float}
@:component typedef Velocity = {x:Float, y:Float}
@:component typedef Health = {points:Int}
@:component typedef Frozen = {}
```

The plugin generates storage at compile time, one buffer or array per
field. It stores `Float` in `Float64Buffer`, `Single` in `Float32Buffer`,
`Int` in `Int32Buffer` and `UInt` in `UInt32Buffer`. The GPU and Rust
libraries can read those hxn buffers directly. The plugin stores other
types in plain arrays.

You can leave out any field marked `@:optional`. The plugin fills it in
from `@:default`, or uses 0, false or null based on the type. It stores
optional `Float`, `Single`, `Int`, `UInt` and `Bool` fields without a
`Null` wrapper.

```haxe
@:component typedef Speed = {
	@:optional @:default(2.5) var value:Float;
	@:optional var boost:Int;
}
```

Use `@:requires` to list other components by their full paths. For
example, `Transform` requires `GlobalTransform`. If you spawn an entity
with `Transform` or add it later, the command adds `GlobalTransform` if
it is missing. The command uses its defaults, so every field on a
required component must be optional.

## Queries

Systems declare component access in their `Query<...>` parameters. The
examples use typedefs from `Components.hx` and pass system classes to
`hxn.me.App.run`. See the [systems guide](../hxnme/docs/systems.md).

```haxe
import Components;
import hxn.me.Res;
import hxn.me.Time;
import hxn.me.entities.Mut;
import hxn.me.entities.Query;
import hxn.me.entities.Without;

class Movement {
	@:system(Update)
	static function move(moving:Query<Mut<Position>, Velocity, Without<Frozen>>, time:Res<Time>) {
		for (e in moving) {
			e.position.x += e.velocity.x * time.delta;
			e.position.y += e.velocity.y * time.delta;
		}
	}
}
```

| Type parameter | What it does |
|---|---|
| `T` | Requires `T` and gives the system read access. |
| `Mut<T>` | Requires `T` and gives the system read and write access. |
| `With<T>` | Requires `T` without exposing its fields. |
| `Without<T>` | Excludes entities that have `T`. |

Each match exposes `entity` and fields named after the readable components
(`Position` becomes `e.position`). Those fields access component storage
directly. The compiler rejects writes without `Mut<T>` and generates
allocation-free loops over matching tables and rows.

Queries also provide `count()`, `contains(entity)` and `get(entity)`.
`get` returns the same view as iteration and throws if the entity does
not match.

```haxe
if (targets.contains(e.target.entity))
	targets.get(e.target.entity).position.x;
```

If you keep the result in the function that calls `get`, the lookup
allocates nothing.

A system can take more than one query. The schedule records which
components each system reads and writes. Use `-D hxnme_dump` to write the
generated schedule and those component names to a file.

## Commands

The `Commands` macros take component values as
`Position({x: 0, y: 0})` and tags as bare types such as `Frozen`.

```haxe
import Components;
import hxn.me.entities.Commands;
import hxn.me.entities.Query;

class Spawner {
	@:system(Start)
	static function spawn(commands:Commands) {
		var player = commands.spawn(Position({x: 0, y: 0}), Velocity({x: 1, y: 0}), Health({points: 3}));
		commands.add(player, Frozen);
		commands.remove(player, Velocity);
	}

	@:system(Update)
	static function cull(commands:Commands, hurt:Query<Health>) {
		for (e in hurt)
			if (e.health.points <= 0)
				commands.despawn(e.entity);
	}
}
```

| Method | What it does |
|---|---|
| `spawn(components...)` | Queues a new entity with these components and returns its `Entity` ID. |
| `add(entity, component)` | Adds the component or replaces its values if the entity already has it. |
| `remove(entity, Type)` | Removes the component from the entity. |
| `despawn(entity)` | Removes the entity from the world. |

Commands run in order after the system returns. You can queue more
commands for the ID that `spawn` returns, as the example does with
`add` and `remove`. Queries in that system do not see the queued
changes. The queue ignores commands for entities that already left the
world.

The queue buffers component values without creating a separate object
for each value.

## Hierarchy

Use hierarchy commands to change an entity's parent. The commands update
both `Parent` and `Children`. The `Children` list keeps children in the
order you attach them.

| Method | What it does |
|---|---|
| `setParent(child, parent)` | Attaches `child` to `parent` and removes it from its old parent's list, if it had one. |
| `removeParent(child)` | Detaches `child` so it becomes a root, an entity with no parent. |
| `despawn(entity)` | Removes the entity and leaves its children in the world as roots. |
| `despawnTree(entity)` | Despawns the entity and its descendants. |

The queue throws when it applies `setParent` if the proposed parent is the
child itself or one of its descendants. Read `Parent` and `Children`
through queries such as `Query<Children>`. Use `get` to look up a parent or
child in a query.

## Transforms

`Transform` stores position, rotation and scale relative to the parent.
For a root, those values are relative to the world. Position uses `x`,
`y` and `z`. Rotation uses a unit quaternion (`qx`, `qy`, `qz`, `qw`).
Scale uses `sx`, `sy` and `sz`. All fields are optional. The defaults
leave the entity at the origin with no rotation and a scale of 1.

```haxe
var ship = commands.spawn(Transform({x: 100, y: 50}));
var turret = commands.spawn(Transform({x: 10, qz: Math.sin(angle / 2), qw: Math.cos(angle / 2)}));
commands.setParent(turret, ship);
```

An entity with `Transform` also gets `GlobalTransform`. This stores its
world-space transform as an affine matrix with three columns (`xx` to
`zz`) and a translation (`tx`, `ty`, `tz`). The fields use `Single` so
the GPU can read the columns directly.

`hxn.me.entities.TransformSystems.propagate` updates these matrices at the
start of `Render`, after `Update`. It works from each root down. The plugin
computes the matrices on the CPU because each child depends on its
parent's matrix. An entity with `GlobalTransform` but no `Transform` of
its own can pass its parent's matrix on to its children.

If your render system reads `GlobalTransform`, order it after
`TransformSystems`.

```haxe
@:system(Render, after = hxn.me.entities.TransformSystems)
static function draw(placed:Query<Sprite, GlobalTransform>) {}
```

## Scenes

A `Scene` is a set of entities and their components, written as JSON. Use
scenes for levels, and for prefabs: scenes with one root entity that you
spawn many times. `commands.spawnScene(scene)` spawns a copy of every
entity in the scene and returns the first root.

```json
{"entities": [
	{"id": "player", "components": {"Position": {"x": 0, "y": 0}, "Target": {"entity": "goal"}}, "children": [
		{"components": {"Label": {"text": "hat"}}}
	]},
	{"id": "goal", "components": {"Position": {"x": 10, "y": 0}}},
	{"scene": "crate.json", "components": {"Position": {"x": 4, "y": 0}}}
]}
```

Each entity can have these fields:

| Field | What it does |
|---|---|
| `id` | Names the entity so that `Entity` fields elsewhere in the file can point to it, as `Target` points to `goal`. |
| `components` | Gives each component's value by name. Optional fields you leave out get their defaults. |
| `children` | Lists entities that get this entity as their parent, in order. |
| `scene` | Copies another scene with one root entity, from a path relative to this file. `components` then replaces or adds to the root's components. |

A scene names a component by its typedef name, such as `Position`. To use
another name, pass it to the metadata, as in `@:component("Hp")`. If two
components share a name, write the full path, such as `game.Position`.
Don't put `Parent` or `Children` in a scene. They come from `children`.

Scenes can hold `Float`, `Single`, `Int`, `UInt`, `Bool`, `String` and
`Entity` fields, and arrays of those types. Mark any other field
`@:transient @:optional`. Scenes skip it, and spawned entities get its
default.

Declare scenes as assets of type `Scene` and load them with `Assets`.
Declare every scene that another scene uses as well, because hxn-assets
only bundles declared files.

```haxe
@:build(hxn.me.Assets.build())
class GameAssets {
	@:asset("levels/one.json") public static var One:AssetRef<Scene>;
	@:asset("prefabs/crate.json") public static var Crate:AssetRef<Scene>;
}
```

`Scene.write(world)` saves every entity in the world as scene JSON.
`Scene.write(world, roots)` saves only `roots` and their descendants.
Entities that a field points to get IDs such as `e1`. To load a save,
pass `Scene.read(text)` to `spawnScene`. `Scene.read` cannot load a
scene that uses other scenes. Load those as assets.

Under `hxn me dev`, a scene reloads in place when you save its file. At
the start of the next frame, the entities spawned from it change to
match. An entity keeps its ID if the new file still has its `id`. Entities
without an `id` are matched by their position in the file. Values in the
file replace the entity's values. Components that the old file gave and
the new one doesn't are removed. Components that your systems added stay.
To get the same behavior outside `hxn me dev`, for example in a test that
calls `scene.replaceWith(Scene.read(text))`, compile with
`-D hxnme_scene_reload`.

## Entities and the world

`Entity` is an ID made up of an index and a generation. The world reuses
freed indices oldest first and gives a reused index its next generation.
That lets `alive(entity)` distinguish a stale ID from the entity that
now uses the same index. Use `Entity.NONE` when there is no entity.

Take `hxn.me.entities.World` as `Res<World>` to read `count` or call
`alive(entity)`. A world holds up to 4,194,304 entities at once.

Entities with the same component set share a table, with one row per
entity and one column per component. Adding or removing a component moves
the entity's row to another table. Queries walk table by table, so the
order can change when an entity moves.

## Knowledge graph

When you compile your app, the plugin adds each component and query to the
app's [knowledge graph seed](../hxnme/docs/knowledge-graph.md), and each
system that takes a query gets a `QUERIES` edge to it. AI agents can then
ask which systems write `Position`.

With [hxnme-kg](../hxnme-kg/README.md), your entities go into the graph
too. To make a component's fields facts of each entity, mark the component
with `@:knowledge` and the fields with `@:fact`. Gameplay code can then
query them, such as the entities with low health.

```haxe
@:knowledge @:component typedef Health = {
	@:fact var points:Float;
	@:fact("label") var name:String;
	var regen:Int;
}
```

A fact gets its name from the component and the field, such as
`Health_points`. Pass a name to use another one, as `label` does. Fact
fields can be `Float`, `Single`, `Int`, `UInt`, `Bool`, `String` and
`Entity`, or arrays of those types. An `Entity` fact holds the entity's ID,
such as `12:0`.

## Compile errors

The compiler rejects these cases.

- A query or command uses a type without an `@:component` typedef.
- A component typedef describes something other than a structure or takes
  type parameters.
- A query lists the same component twice or produces conflicting field
  names. This can happen with two types named `Position` from different
  packages, or with a component named `Entity`.
- A system writes to a field through a read-only query.
- A command omits the value for a component with fields or supplies a
  value for a tag.
- A spawn lists the same component twice.
- A component value omits a required field or includes an unknown field.
- A field uses `@:default` without `@:optional`.
- A component listed in `@:requires` has a required field.
- A call to `spawn`, `add` or `remove` names `Parent` or `Children`.
- A field uses `@:transient` without `@:optional`.
- `@:component` gets an argument that is not a string.
- A field uses `@:fact` in a component without `@:knowledge`, or a
  component with `@:knowledge` has no `@:fact` field.
- A `@:fact` field has a type that a fact cannot hold, or the fact name is
  `id` or is not made of letters, digits and `_`.

## Checks

Run each command from this package's directory.

```
cd tests/entities && hxn check hl cpp cppia app.hxml --vm ash
cd tests/hierarchy && hxn check hl cpp cppia app.hxml --vm ash
cd tests/scenes && hxn check hl cpp cppia app.hxml --vm ash
cd tests/scene-assets && hxn check hl cpp cppia app.hxml --vm ash
cd tests && haxe entity-errors.hxml
```

`bench` measures the time to spawn, visit and despawn one entity. Close
other programs, and run it on one runtime at a time:

```
cd bench && hxn run cpp app.hxml
```
