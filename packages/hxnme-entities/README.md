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
`contains(entity)`.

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
- A component value lacks a field.

## Checks

In the directory of this package:

```
cd tests/entities && hxn check hl cpp cppia app.hxml --vm ash
cd tests && haxe entity-errors.hxml
```
