# hxnme-entities

hxnme-entities stores the entities of an hxnme app and their components.
Its package is `hxn.me.entities`. [Systems](../hxnme/docs/systems.md) read
the entities through typed queries, and spawn and despawn them through
commands. List the plugin in the `hxnme.toml` colocated with the app's
program file:

```toml
plugins = ["hxnme-entities"]
```

## Components

Each component is a typedef of a structure, with `@:component`:

```haxe
@:component typedef Position = {x:Float, y:Float}
@:component typedef Velocity = {x:Float, y:Float}
@:component typedef Health = {points:Int}
@:component typedef Frozen = {}
```

The typedef is a schema only. At compile time, the plugin generates the
storage of each component. Each field of type `Float`, `Single`, `Int` or
`UInt` gets an hxn typed buffer of the same precision: `Float64Buffer`,
`Float32Buffer`, `Int32Buffer` or `UInt32Buffer` of the `hxn` package. The
GPU and Rust libraries read the buffer without a copy. Each field of another type gets
an array. Components without fields, such as `Frozen`, only mark the
entities that have them.

Each field with `@:optional` can be left out of a component value. It then
gets the value of its `@:default`, or else 0, false or null. Optional
fields of type `Float`, `Single`, `Int`, `UInt` and `Bool` are stored
without `Null`:

```haxe
@:component typedef Speed = {
	@:optional @:default(2.5) var value:Float;
	@:optional var boost:Int;
}
```

`@:requires` on a component lists the components that an entity gets with
it, by their full paths. When a command spawns an entity with the component,
or adds the component, the entity also gets each listed component that it
does not have, with its defaults. Each field of a listed component must be
optional. `Transform` requires `GlobalTransform` in this way.

## Queries

Systems take `Query<...>` with the components that they use. The examples
below put the component typedefs in `Components.hx`, and the app passes
the classes of its systems to `hxn.me.App.run`, as the
[systems guide](../hxnme/docs/systems.md) describes:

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

| Type parameter | Meaning |
|---|---|
| `T` | The entity has the component `T`, and the system reads it. |
| `Mut<T>` | The entity has the component `T`, and the system reads and writes it. |
| `With<T>` | The entity has the component `T`. The system does not read it. |
| `Without<T>` | The entity does not have the component `T`. |

Each item of the loop has the field `entity`, and a field for each
component that the system reads. The field has the name of the type with a
lower-case first letter, such as `position` for `Position`. The fields of
the component read and write its buffers directly. The compiler rejects a
write to a component that the system only reads, such as
`e.velocity.x = 0` in the system above. The loop compiles to two plain
loops, over the tables of the world and over their rows, and allocates
nothing.

Each query also has `count()`, the number of entities that it matches, and
`contains(entity)`. `get(entity)` returns the item of one entity, with the
same fields as an item of the loop. It throws if the query does not match
the entity, so check with `contains` first when the entity can be missing:

```haxe
if (targets.contains(e.target.entity))
	targets.get(e.target.entity).position.x;
```

Like the loop, `get` allocates nothing, as long as the item stays in the
function that calls `get`.

The schedule records the components that each system reads and writes.
With `-D hxnme_dump`, the compiler writes the generated schedule to a file,
with these names for each system. Each system can take more than one query.

## Commands

Systems take `Commands` to change the entities. The macros of `Commands`
take each component as its type with the value, such as
`Position({x: 0, y: 0})`, and a component without fields as its type
alone, such as `Frozen`:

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

| Method | Does |
|---|---|
| `spawn(components...)` | Spawns an entity with the components, and returns its `Entity`. |
| `add(entity, component)` | Gives the entity the component. If the entity has it, the values change. |
| `remove(entity, Type)` | Takes the component from the entity. |
| `despawn(entity)` | Takes the entity out of the world. |

The values go into a buffer of the commands, so a command allocates no
object for them.

The commands apply in order after the system returns. Until then, the
queries of the system do not change, and the spawned entity is not in the
world yet. Later commands of the same system can use its `Entity`, as the
`add` and `remove` above do, because they apply after the spawn. Commands for an entity that is no longer in the world do
nothing.

## Hierarchy

Entities can have a parent. `Parent` holds the parent of an entity, and
`Children` holds the children of an entity, in the order that they got
their parent. Commands change both, and keep them in step:

| Method | Does |
|---|---|
| `setParent(child, parent)` | Makes `parent` the parent of `child`. If `child` had a parent, it leaves that parent's children. |
| `removeParent(child)` | Takes the parent from `child`, so that it becomes a root. |
| `despawn(entity)` | Despawns the entity. Each of its children loses its parent and becomes a root. |
| `despawnTree(entity)` | Despawns the entity and its descendants. |

Applying `setParent` throws if the parent is the child or one of its
descendants. `spawn`, `add` and `remove` do not take `Parent` or
`Children`. Read them with queries, such as `Query<Children>`, and look up
the parent or a child with `get`.

## Transforms

`Transform` places an entity relative to its parent, or to the world if it
has no parent. It has a position (`x`, `y`, `z`), a rotation as a unit
quaternion (`qx`, `qy`, `qz`, `qw`) and a scale (`sx`, `sy`, `sz`). Each
field is optional, and the default is no move, no rotation and a scale of
1. For a 2D rotation by `angle` radians, set `qz` to `Math.sin(angle / 2)`
and `qw` to `Math.cos(angle / 2)`:

```haxe
var ship = commands.spawn(Transform({x: 100, y: 50}));
var turret = commands.spawn(Transform({x: 10, qz: Math.sin(angle / 2), qw: Math.cos(angle / 2)}));
commands.setParent(turret, ship);
```

Each entity that gets a `Transform` also gets a `GlobalTransform`. It places
the entity in the world, as an affine matrix of three columns, `xx` to
`zz`, and a translation, `tx`, `ty` and `tz`. The fields are `Single`, so
the GPU reads the columns as they are.

The plugin's system `hxn.me.entities.TransformSystems.propagate` sets each
`GlobalTransform` at the start of `Render`, after the app's `Update`
systems move the entities. It sets each root first, then the descendants of
each root, so a parent is set before its children. Each entity without a
`Transform` passes the `GlobalTransform` of its parent on to its children.
Systems that read `GlobalTransform` in `Render` run after it:

```haxe
@:system(Render, after = hxn.me.entities.TransformSystems)
static function draw(placed:Query<Sprite, GlobalTransform>) {}
```

The system computes the matrices on the CPU, because each one depends on
the one of its parent.

## Entities and the world

`Entity` identifies one entity. It holds an index and a generation. When an
entity is despawned, a later entity can get its index, with the next
generation, so the old `Entity` no longer refers to anything. The world uses
the free indices in the order that it freed them. `Entity.NONE` refers to no
entity.

`hxn.me.entities.World` is the resource that holds the entities. Take it
as `Res<World>` for the field `count`, the number of entities, and the
method `alive(entity)`. Each world holds
up to 4194304 entities at one time.

The world keeps the entities that have the same set of components in one
table, with one row for each entity and one column for each component. A
query walks the tables that match it. When an entity gains or loses a
component, the world moves its row to the table of its new set. So a query
visits the entities by table, and the order changes when entities move.

## Compile errors

Each of these is a compile error:

- A query or a command uses a type that is not a typedef with `@:component`.
- A component typedef is not a structure, or it has type parameters.
- A query takes a component more than once.
- A query reads two components whose item fields have the same name, such
  as two types named `Position` in two packages, or a component named
  `Entity`.
- A system writes a field of a component that its query only reads.
- A command gives a component with fields no value, or gives a component
  without fields a value.
- A spawned entity gets a component more than once.
- A component value lacks a field that is not optional, or has a field
  that the component does not have.
- A field has `@:default` without `@:optional`.
- A component requires a component with a field that is not optional.
- A command spawns, adds or removes `Parent` or `Children`.

## Checks

In the directory of this package:

```
cd tests/entities && hxn check hl cpp cppia app.hxml --vm ash
cd tests/hierarchy && hxn check hl cpp cppia app.hxml --vm ash
cd tests && haxe entity-errors.hxml
```
