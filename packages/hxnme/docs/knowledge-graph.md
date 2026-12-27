# Knowledge graph

Build an hxnme app to get `hxnme-graph.json` alongside the compiled
program. The file is a snapshot of the app's plugins, phases, systems
and resources. Use it to find a system's source location, trace its
ordering constraints, or see which plugin adds it. Plugins can extend
the graph with their own nodes, including the components and queries
from [hxnme-entities](../../hxnme-entities/README.md).

The generated schedule runs independently of the graph. The file uses
the batch format for seeding a `KnowledgeGraph` in
[hxn-graphdb](https://github.com/hx-n/hxn-graphdb).

At runtime, the optional graph plugin loads the seed and can capture
live entities and their component facts. Gameplay code can query app
structure, lore and captured state with Cypher. See the
[hxnme-kg guide](../../hxnme-kg/README.md) for runtime setup.

## Queries from the command line

With the `hxnme-kg` haxelib installed, run `hxn me graph` from the app
directory. It uses the newest seed under `bin` by modification time.
Use `--seed` to select a file and `--vm` to choose the VM, as with `hxn run`.
Each query prints a tab-separated header and one line per row, with
each value encoded as JSON.

The first query lists systems in `Update` with their source locations
and schedule positions. The second finds systems whose queries declare
write access to `Position`.

```
hxn me graph "MATCH (s:System)-[:System__IN_PHASE__Phase]->(f:Phase) WHERE f.id = 'Update' RETURN s.id, s.file, s.line, s.position"
hxn me graph "MATCH (s:System)-[:System__QUERIES__Query]->(:Query)-[:Query__WRITES__Component]->(c:Component) WHERE c.name = 'Position' RETURN s.id"
```

## The file

The default path is next to the compiled output, for example
`bin/app/hl/hxnme-graph.json`. Override it with `-D hxnme_graph=<path>`.
The file contains a JSON array of batches with namespace `hxnme` and
source `compiler`. Each batch contains up to 256 nodes.

Paths are relative to the directory containing `hxnme.toml`, or to the
compiler's working directory if the app has no project file. Paths
outside that directory are absolute.

## Nodes and edges

| Node | `id` | Facts | Outgoing edges |
|---|---|---|---|
| `Plugin` | Haxelib name | `class`, `description`, `manifest`, `platforms`, `position` in the start order | `REQUIRES` to `Plugin`, `ADDS` to `System` |
| `Phase` | Phase name | `position` in the frame | |
| `System` | Method path, e.g. `game.Movement.move` | `name`, `owner` (the class), `description`, `file`, `line`, `position` within the phase | `IN_PHASE` to `Phase`, `RUNS_AFTER` to `System`, `READS` and `WRITES` to `Resource`, plus edges from parameter types |
| `Resource` | Type | `file`, `line` | |
| `Component` | Type | `name` in scenes, `fields`, `facts`, `file`, `line` | `REQUIRES` to `Component` |
| `Query` | Type, e.g. `Query<Mut<game.Position>, game.Velocity>` | | `READS`, `WRITES`, `WITH` and `WITHOUT` to `Component` |

`RUNS_AFTER` records the constraints declared with `after` and `before`.
For the resolved order within a phase, sort by the system's `position`.
A system with a `Query<...>` parameter links to it through `QUERIES`.

Cypher uses hxn-graphdb's edge table names, which follow
`Source__RELATION__Target`. For example, write a system's resource write
edge as `-[:System__WRITES__Resource]->`.

## Adding nodes from a plugin

Attach `@:hxnme.graph` to a type to contribute schemas and nodes as JSON.
Plugin macros can build the metadata with `entry`, `fact`, `relation` and
`place` from `hxn.me.macro.Graph`. The kernel collects the metadata
after typing, including from types cached by the compilation server.

On a system parameter type, `@:hxnme.graphEdge(relation, schema, id)`
adds a `relation` edge from each system that takes that parameter to
the node identified by `schema` and `id`. The target node describes
the parameter's access, so the graph omits that parameter's
`@:hxnme.reads` and `@:hxnme.writes` from the system's resource edges.
`Query<...>` uses
`@:hxnme.graphEdge("QUERIES", "Query", <its type>)`.

If a class in the app carries `@:hxnme.graphSeed`, the compiler also
embeds the seed as the Haxe resource `hxnme.graph`. hxnme-kg reads that
resource at startup.
