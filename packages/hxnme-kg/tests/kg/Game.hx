import Comps;
import hxn.Future;
import hxn.Unit;
import hxn.graphdb.KnowledgeQuery;
import hxn.me.Lifecycle;
import hxn.me.ResMut;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.Mut;
import hxn.me.entities.Query;
import hxn.me.entities.Without;
import hxn.me.kg.AppGraph;

/**
	Spawns three entities, captures them, and prints what Cypher queries
	find about the app's structure and its entities. Then it despawns one
	entity and captures again.
**/
class Game {
	static var hero = Entity.NONE;
	static var sidekick = Entity.NONE;
	static var step = 0;
	static var frames = 0;

	@:system(Start)
	static function spawn(commands:Commands) {
		hero = commands.spawn(Position({x: 0, y: 0}), Health({points: 3, name: "hero", hidden: 7}));
		sidekick = commands.spawn(Position({x: 1, y: 0}));
		commands.setParent(sidekick, hero);
		commands.spawn(Position({x: 2, y: 0}), Frozen);
	}

	@:system(Update, description = "Moves each entity that is not frozen")
	static function move(moving:Query<Mut<Position>, Without<Frozen>>) {
		for (e in moving)
			e.position.y += 1;
	}

	@:system(Update, after = move)
	static function check(graph:AppGraph, commands:Commands, lifecycle:ResMut<Lifecycle>) {
		frames++;
		if (frames > 600)
			fail("the knowledge graph checks did not finish");
		switch step {
			case 0:
				step = 1;
				var ns = {ns: graph.namespace};
				graph.capture()
					.flatMap(_ -> print("plugins", graph.query("MATCH (p:Plugin) WHERE p._hxn_namespace = $ns AND p._hxn_deleted = false RETURN p.id, p.position ORDER BY p.position", ns)))
					.flatMap(_ -> print("update systems", graph.query("MATCH (s:System)-[:System__IN_PHASE__Phase]->(f:Phase) WHERE f.id = 'Update' AND s._hxn_namespace = $ns RETURN s.id, s.position, s.description ORDER BY s.position", ns)))
					.flatMap(_ -> print("systems that write Position", graph.query("MATCH (s:System)-[:System__QUERIES__Query]->(q:Query)-[:Query__WRITES__Component]->(c:Component) WHERE c.name = 'Position' AND s._hxn_namespace = $ns RETURN s.id, q.id ORDER BY s.id, q.id", ns)))
					.flatMap(_ -> print("systems that run after move", graph.query("MATCH (s:System)-[:System__RUNS_AFTER__System]->(m:System) WHERE m.name = 'move' AND s._hxn_namespace = $ns RETURN s.id ORDER BY s.id", ns)))
					.flatMap(_ -> print("systems of hxnme-kg", graph.query("MATCH (p:Plugin)-[:Plugin__ADDS__System]->(s:System) WHERE p.id = 'hxnme-kg' AND p._hxn_namespace = $ns RETURN s.id, s.line ORDER BY s.id", ns)))
					.flatMap(_ -> print("components", graph.query("MATCH (c:Component) WHERE c._hxn_namespace = $ns AND c.file = 'Comps.hx' RETURN c.id, c.name, c.fields, c.facts, c.line ORDER BY c.line", ns)))
					.flatMap(_ -> print("entities", graph.query("MATCH (e:Entity)-[:Entity__HAS__Component]->(c:Component) WHERE e._hxn_namespace = $ns AND e._hxn_deleted = false RETURN e.id, c.name ORDER BY e.id, c.name", ns)))
					.flatMap(_ -> print("facts", graph.query("MATCH (e:Entity) WHERE e._hxn_namespace = $ns AND e._hxn_deleted = false RETURN e.id, e.Health_points, e.label ORDER BY e.id", ns)))
					.flatMap(_ -> print("children", graph.query("MATCH (c:Entity)-[:Entity__CHILD_OF__Entity]->(p:Entity) WHERE c._hxn_namespace = $ns RETURN c.id, p.id ORDER BY c.id", ns)))
					.then(_ -> step = 2, e -> fail(e.message));
			case 2:
				step = 3;
				commands.despawn(sidekick);
			case 3:
				step = 4;
				var ns = {ns: graph.namespace};
				graph.capture()
					.flatMap(_ -> print("entities after a despawn", graph.query("MATCH (e:Entity) WHERE e._hxn_namespace = $ns AND e._hxn_deleted = false RETURN e.id ORDER BY e.id", ns)))
					.then(_ -> {
						Sys.println("Knowledge graph checks passed");
						(lifecycle : Lifecycle).quit();
					}, e -> fail(e.message));
			case _:
		}
	}

	static function print(title:String, query:Future<KnowledgeQuery>):Future<Unit> {
		return query.map(result -> {
			Sys.println('$title:');
			for (row in result.rows)
				Sys.println("  " + [for (value in row) Std.string(value)].join(" | "));
			return Unit.Nothing;
		});
	}

	static function fail(message:String) {
		Sys.println(message);
		Sys.exit(1);
	}
}
