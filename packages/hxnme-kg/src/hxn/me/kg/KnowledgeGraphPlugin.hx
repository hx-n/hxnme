package hxn.me.kg;

/**
	`KnowledgeGraphPlugin` keeps a knowledge graph of the app in hxn-graphdb: the
	plugins, phases, systems, resources, components and queries that the
	compiler found, and the entities of the world with their facts. Gameplay
	code queries it for lore and state, and AI agents query it to learn how
	the app works. Systems take `AppGraph` to capture the entities and to
	query the graph.
**/
@:plugin("hxnme-kg", description = "Keeps a knowledge graph of the app's structure and entities, for gameplay and for AI agents")
@:systems(KnowledgeGraphSystems)
class KnowledgeGraphPlugin {
	public function new() {}

	public function start():Void {}
}
