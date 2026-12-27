# hxnme-kg

hxnme-kg keeps a knowledge graph of your hxnme app, stored with
hxn-graphdb. The graph holds the app's plugins, systems, components and
queries, and its live entities with the facts of their components. Your
gameplay code queries it for lore and state with Cypher, and AI agents
query it to learn how the app works.

## Setup

Add the plugin to the `hxnme.toml` next to your app's program file. It
needs [hxnme-entities](../hxnme-entities/README.md).

```toml
plugins = ["hxnme-entities", "hxnme-kg"]

[kg]
namespace = "my-game"
interval = 1.0
```

| Key | What it does |
|---|---|
| `kg.namespace` | The namespace of your app's nodes. `hxnme` by default. |
| `kg.interval` | Seconds between captures of the entities. With 0, the default, the plugin captures only on request. |

Import the plugin's types from `hxn.me.kg`.

## The graph

When your app starts, the graph receives the
[seed](../hxnme/docs/knowledge-graph.md) that the compiler wrote: a `Plugin`,
`Phase`, `System`, `Resource`, `Component` and `Query` node for each part of
your app, with its source file and line.

Each capture adds an `Entity` node for every entity in the world. Its `id`
is the entity's ID, such as `12:0`. It has a `HAS` edge to each of its
components and a `CHILD_OF` edge to its parent. The fields that you mark
with `@:fact` on a component with `@:knowledge` become facts of the entity,
such as `Health_points`. The
[entities guide](../hxnme-entities/README.md#knowledge-graph) shows how.
Each capture replaces the one before, and entities that left the world are
deleted from the graph.

## Queries

Systems take `AppGraph` as a parameter. `query` runs Cypher with named
parameters, after the seed and every capture that started before it are in
the graph. `capture` adds the world as it is at the time of the call.

```haxe
import hxn.me.kg.AppGraph;

class Lore {
	static var asked = false;

	@:system(Update)
	static function weakest(graph:AppGraph) {
		if (asked)
			return;
		asked = true;
		graph.capture();
		graph.query("MATCH (e:Entity) WHERE e._hxn_namespace = $ns AND e._hxn_deleted = false AND e.Health_points < 2 RETURN e.id, e.label", {ns: graph.namespace})
			.then(result -> for (row in result.rows) trace(row));
	}
}
```

Scope each node to your namespace with `_hxn_namespace`, and leave out
deleted entities with `_hxn_deleted = false`. hxn-graphdb calls each edge
table `Source__RELATION__Target`, so you write an edge as in
`-[:Entity__CHILD_OF__Entity]->`.

Your own [hxn-graphdb](https://github.com/hx-n/hxn-graphdb) `@:knowledge`
types can share the graph. Publish them through `graph.graph`, the
`KnowledgeGraph`, after it opens.

Each capture copies every entity, so it allocates. Call `capture` only when
the game needs fresh data. If you set `kg.interval`, make it long enough for
the size of your world.

## From the command line

`hxn me graph` runs Cypher on the seed of the last compile, without running
the app. Agents use it to find the systems and components they change.

```
hxn me graph "MATCH (s:System)-[:System__QUERIES__Query]->(:Query)-[:Query__WRITES__Component]->(c:Component) WHERE c.name = 'Position' RETURN s.id, s.file, s.line"
```

## Checks

Run each command from this package's directory.

```
cd tests/kg && hxn check hl cpp cppia app.hxml --vm ash
```
