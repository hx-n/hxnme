---
name: hxnme-kg
description: Keep and query a knowledge graph of an hxnme app with the hxnme-kg haxelib (package `hxn.me.kg`), on HashLink, Ash, hxcpp, CPPIA and wasm. Use it when gameplay code queries lore, state or entities with Cypher, or when an app captures its entities into hxn-graphdb. Use it also when an agent queries the app's structure with `hxn me graph`, and for changes to the plugin.
---

# hxnme-kg

## Setup

List the plugin after hxnme-entities, which it requires, in the app's
`hxnme.toml`:

```toml
plugins = ["hxnme-entities", "hxnme-kg"]

[kg]
namespace = "my-game"   # the namespace of the nodes, "hxnme" by default
interval = 1.0          # seconds between captures, 0 (the default) captures only on request
```

## AppGraph

Systems take `hxn.me.kg.AppGraph` as a parameter. The schedule creates one,
which opens an in-memory `KnowledgeGraph` and loads the seed that the
compiler wrote: the `Plugin`, `Phase`, `System`, `Resource`, `Component` and
`Query` nodes of the app.

- `capture():Future<Unit>` adds one `Entity` node for each entity, with a
  `HAS` edge to each component, a `CHILD_OF` edge to its parent, and the
  `@:fact` fields of its `@:knowledge` components. It reads the world at the
  time of the call, so commands queued in the same system are not in it.
  Entities that left the world get tombstones.
- `query(cypher, ?parameters)` runs after the seed and every earlier capture.
  Pass parameters as an object, such as `{ns: graph.namespace}`.
- `graph` is the `KnowledgeGraph`, after it opens, for the app's own
  hxn-graphdb types. `namespace` and `interval` come from hxnme.toml.

`KnowledgeGraphSystems.capture` runs in `Render` after `TransformSystems`.
Each `interval` seconds, if the last capture is in the graph, it captures
again.
A capture copies every entity and allocates, so keep it out of every frame.

```haxe
graph.capture();
graph.query("MATCH (e:Entity)-[:Entity__HAS__Component]->(c:Component) WHERE e._hxn_namespace = $ns AND e._hxn_deleted = false AND c.name = 'Health' RETURN e.id, e.Health_points", {ns: graph.namespace})
	.then(result -> for (row in result.rows) trace(row));
```

Filter each node on `_hxn_namespace` and `_hxn_deleted = false`. Edge tables
are `Source__RELATION__Target`. `order` is a Cypher keyword, so the run order
of a system is its `position` fact, and `ORDER BY s.position` lists systems in
run order.

The plugin adds `-sALLOW_MEMORY_GROWTH=1` to Emscripten links, because the
graph grows with the app.

## Command line

`hxn me graph "<cypher>" ["<cypher>" ...]` queries the newest
`hxnme-graph.json` under `bin` without running the app, with
`tools/hxn/me/kg/cli/Query.hx`. `--seed <file>` picks another seed, and
`--vm` the VM. The
[knowledge graph guide](https://github.com/hx-n/hxnme/blob/main/packages/hxnme/docs/knowledge-graph.md)
lists every node, fact and edge.

## Checks

```
cd tests/kg && hxn check hl cpp cppia app.hxml --vm ash
```

Follow the
[hxnme agent rules](https://github.com/hx-n/hxnme/blob/main/AGENTS.md) and the
[kernel skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme/SKILL.md).
