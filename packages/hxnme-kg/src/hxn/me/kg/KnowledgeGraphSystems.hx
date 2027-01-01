package hxn.me.kg;

import hxn.me.Res;
import hxn.me.Time;

/** The systems of `KnowledgeGraphPlugin`. **/
class KnowledgeGraphSystems {
	/**
		Captures the entities each `kg.interval` seconds, when the
		capture before it is in the graph.
	**/
	@:system(Render, after = hxn.me.entities.TransformSystems, description = "Captures the entities into the knowledge graph at the rate that hxnme.toml sets")
	static function capture(graph:AppGraph, time:Res<Time>) {
		graph.tick((time : Time).elapsed);
	}

	@:system(Quit, description = "Closes the knowledge graph")
	static function close(graph:AppGraph)
		graph.close();
}
