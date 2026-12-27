package hxn.me.kg.cli;

import haxe.Json;
import hxn.graphdb.KnowledgeBatch;
import hxn.graphdb.KnowledgeGraph;
import hxn.graphdb.KnowledgeSnapshot;
import sys.io.File;

/**
	Loads the knowledge graph seed that the compiler wrote for an app, runs
	Cypher queries on it, and prints each result: a line with the column
	names, then a line for each row, with the values as JSON separated by
	tabs. `hxn me graph` runs it. The file that the environment variable
	`HXNME_GRAPH_REQUEST` refers to holds `{"seed": path, "queries": [...]}`.
**/
class Query {
	static function main() {
		var request:Dynamic = Json.parse(File.getContent(Sys.getEnv("HXNME_GRAPH_REQUEST")));
		var graph = KnowledgeGraph.open().await();
		var batches:Array<Dynamic> = Json.parse(File.getContent(request.seed));
		for (batch in batches) {
			var snapshots = [];
			for (node in (batch.nodes : Array<Dynamic>)) {
				var links:Array<Array<String>> = [for (row in (node.links : Array<Dynamic>)) [for (id in (row : Array<Dynamic>)) (id : String)]];
				snapshots.push(new KnowledgeSnapshot(schema(node.schema), node.id, node.facts, links, null));
			}
			graph.apply(new KnowledgeBatch(batch.namespace, batch.source, batch.revision, snapshots)).await();
		}
		var code = 0;
		for (text in (request.queries : Array<Dynamic>)) {
			try {
				var result = graph.query(text).await();
				Sys.println(result.columns.join("\t"));
				for (row in result.rows)
					Sys.println([for (value in row) Json.stringify(value)].join("\t"));
			} catch (error:haxe.Exception) {
				Sys.println('the query fails: ${error.message}');
				code = 1;
			}
		}
		graph.close().await();
		Sys.exit(code);
	}

	static function schema(value:Dynamic):hxn.graphdb.KnowledgeSchema {
		return {
			name: value.name,
			version: value.version,
			identity: value.identity,
			facts: [for (f in (value.facts : Array<Dynamic>)) {name: (f.name : String), kind: (f.kind : String), nullable: (f.nullable : Bool)}],
			relations: [
				for (r in (value.relations : Array<Dynamic>))
					{name: (r.name : String), target: (r.target : String), many: (r.many : Bool), nullable: (r.nullable : Bool)}
			],
			spatial: null
		};
	}
}
