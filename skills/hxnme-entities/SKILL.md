---
name: hxnme-entities
description: Store entities and components in an hxnme app with the hxnme-entities haxelib (package `hxn.me.entities`), the ECS plugin of the hxn media engine, on HashLink, Ash, hxcpp and CPPIA. Use when an app declares components, iterates entities with Query, spawns, despawns, adds or removes components with Commands, spawns, saves or reloads scenes and prefabs, marks component fields as knowledge graph facts, or when changing the plugin itself.
---

# hxnme-entities

## Setup

List the plugin in the app's `hxnme.toml`:

```toml
plugins = ["hxnme-entities"]
```

## Components

Declare each component as a typedef of a structure with `@:component`:

```haxe
@:component typedef Position = {x:Float, y:Float}
@:component typedef Frozen = {}
```

The plugin generates a column class for each component in
`hxn.me.entities.gen`. Fields of type `Float`, `Single`, `Int` and `UInt`
are hxn typed buffers (`Float64Buffer`, `Float32Buffer`, `Int32Buffer`,
`UInt32Buffer`) that double when full. Other fields are arrays. Use `Single`
for data that the GPU reads. Components without fields are tags.
Components are typedefs.

`@:optional` fields can be left out of a value, and get `@:default(v)` or
0, false or null. Basic optional fields are stored without `Null`.
`@:requires(full.Path)` on a component adds that component, with its
defaults, when the first one is spawned or added. Its fields must all be
optional.

## Queries

```haxe
@:system(Update)
static function move(moving:Query<Mut<Position>, Velocity, Without<Frozen>>, time:Res<Time>) {
	for (e in moving)
		e.position.x += e.velocity.x * time.delta;
}
```

Type parameters: `T` reads, `Mut<T>` reads and writes, `With<T>` and
`Without<T>` filter. Each item has `entity` and one field per read
component, named with a lower-case first letter. Writing a field of a
component without `Mut` is a compile error. `Query<...>` is a
`@:genericBuild` type. The generated query, iterator and item views inline
into two plain loops with no allocation, so keep the item inside the loop
and do not store it or pass it to a function that is not inline. Each query has
`count()`, `contains(entity)` and `get(entity)`, which returns the item of
one entity and throws if the query does not match it.

## Commands

```haxe
var e = commands.spawn(Position({x: 0, y: 0}), Frozen);
commands.add(e, Velocity({x: 1, y: 0}));
commands.remove(e, Frozen);
commands.despawn(e);
```

The macros write each value into a staging column, with no object. The
commands apply in order when the system returns, through the
`@:hxnme.afterSystem` method `apply`. The spawned entity is in the world only
after that. Commands for an entity that is gone do nothing.

## Hierarchy and transforms

`commands.setParent(child, parent)`, `removeParent(child)`, `despawn(e)`
(children become roots) and `despawnTree(e)` keep `Parent {entity}` and
`Children {list}` in step. The macros reject spawning, adding or removing
those two. Each parent cycle throws when the commands apply, and the queue is
dropped.

`Transform` (`x y z`, quaternion `qx qy qz qw`, scale `sx sy sz`, all
optional) requires `GlobalTransform` (columns `xx`..`zz`, translation
`tx ty tz`, `Single`). `TransformSystems.propagate` sets every
`GlobalTransform` at the start of `Render`, roots first, through a reused
stack, with no allocation. Order render systems with
`after = hxn.me.entities.TransformSystems`. Compute in `Float` locals and
store into the `Single` fields, as the system does.

## Scenes

`Scene` holds entities read from JSON: `{"entities": [{"id", "components",
"children", "scene"}]}`, all four optional. `components` maps each component
name (the typedef name, `@:component("Name")`, or the full path when two
share a name) to its value. `id` names an entity for `Entity` fields of
other entities. `scene` copies another scene with one root (a prefab), and
`components` replace or add to the root's. Scene fields: `Float`, `Single`,
`Int`, `UInt`, `Bool`, `String`, `Entity` and arrays of these. Mark other
fields `@:transient @:optional`. Never give `Parent` or `Children`: they
come from `children`.

Load scenes as `AssetRef<Scene>` and declare every scene that another uses.
`commands.spawnScene(scene)` copies the rows (no parsing) and returns the
first root. `Scene.write(world, ?roots)` saves entities as JSON, and
`Scene.read(text)` reads a scene that uses no other. Under `hxn me dev`, or
with `-D hxnme_scene_reload`, spawned entities follow scene changes in
`Begin`, matched by id, else by their place in the file. Components that
systems added stay.

## Knowledge graph

Each component and query is a node of the app's knowledge graph seed, and
each system gets a `QUERIES` edge to each query it takes. With hxnme-kg,
`@:knowledge` on a component and `@:fact` or `@:fact("name")` on its fields
make those fields facts of each `Entity` node, named `<Component>_<field>`
by default. Facts hold `Float`, `Single`, `Int`, `UInt`, `Bool`, `String`,
`Entity` (as its ID, such as `12:0`) and arrays of those.

## World

`Res<World>` has `count` and `alive(entity)`. Entities with the same set of
components share a table. Adding or removing a component moves the row to
another table, so do it through commands and not in every frame for many
entities. `Entity` packs a 22-bit index and a 10-bit generation in an
`Int`. The world reuses freed indices oldest first.

## Checks

```
cd tests/entities && hxn check hl cpp cppia app.hxml --vm ash
cd tests/hierarchy && hxn check hl cpp cppia app.hxml --vm ash
cd tests/scenes && hxn check hl cpp cppia app.hxml --vm ash
cd tests/scene-assets && hxn check hl cpp cppia app.hxml --vm ash
cd tests && haxe entity-errors.hxml
```

Follow the
[hxnme agent rules](https://github.com/hx-n/hxnme/blob/main/AGENTS.md) and the
[kernel skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme/SKILL.md).
