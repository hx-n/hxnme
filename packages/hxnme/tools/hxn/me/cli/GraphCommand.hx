package hxn.me.cli;

import haxe.Json;
import haxe.io.Path;
import hxn.cli.Context;
import hxn.cli.Failure;
import sys.FileSystem;
import sys.io.File;

/**
	Runs Cypher queries on the knowledge graph of an app: its plugins,
	phases, systems, resources, components and queries, as the last compile
	of the app found them. Each result prints the column names on one line,
	then each row on a line, with the values as JSON separated by tabs. It
	needs the hxnme-kg haxelib, which runs the queries with hxn-graphdb.
**/
class GraphCommand implements hxn.cli.Command {
	/** The Cypher queries, such as `"MATCH (s:System) RETURN s.id, s.file, s.line"`. **/
	@:arg @:value("query") var queries:Array<String>;

	/** The seed that the compiler wrote. By default, the newest `hxnme-graph.json` under `bin`. **/
	@:option @:value("file") var seed:Null<String>;

	/** The VM that runs HashLink bytecode, with its options, as for `hxn run`. **/
	@:option @:value("command") var vm:Null<String>;

	public function run(context:Context):Int {
		if (queries.length == 0)
			throw new Failure("Give a Cypher query, such as: hxn me graph \"MATCH (s:System) RETURN s.id\"");
		var file = seed == null ? newest(Path.join([context.cwd, "bin"])) : Path.join([context.cwd, seed]);
		if (file == null)
			throw new Failure('${Path.join([context.cwd, "bin"])} has no hxnme-graph.json: compile the app first, such as with hxn run hl app.hxml');
		if (!FileSystem.exists(file))
			throw new Failure('$file does not exist');
		var kg = Tool.find("hxnme-kg");
		if (kg == null)
			throw new Failure("hxn me graph needs the haxelib `hxnme-kg`: install it with `haxelib install hxnme-kg`");
		var dir = Path.join([Path.directory(file), "hxnme-graph-query"]);
		if (!FileSystem.exists(dir))
			FileSystem.createDirectory(dir);
		var hxml = Path.join([dir, "query.hxml"]);
		File.saveContent(hxml, ["-lib hxnme-kg", '-cp ${Path.join([kg, "tools"])}', "-main hxn.me.kg.cli.Query", ""].join("\n"));
		var request = Path.join([dir, "request.json"]);
		File.saveContent(request, Json.stringify({seed: FileSystem.absolutePath(file), queries: queries}));
		Sys.putEnv("HXNME_GRAPH_REQUEST", FileSystem.absolutePath(request));
		var args = ["run", "hl", "query.hxml"];
		if (vm != null)
			args = args.concat(["--vm", vm]);
		var cwd = Sys.getCwd();
		Sys.setCwd(dir);
		var code = Sys.command("hxn", args);
		Sys.setCwd(cwd);
		return code;
	}

	// Returns the newest hxnme-graph.json under `dir`, or null.
	static function newest(dir:String):Null<String> {
		var found:Null<String> = null;
		var time = 0.0;
		function walk(path:String) {
			if (!FileSystem.exists(path) || !FileSystem.isDirectory(path))
				return;
			for (entry in FileSystem.readDirectory(path)) {
				var child = Path.join([path, entry]);
				if (entry == "hxnme-graph.json") {
					var modified = FileSystem.stat(child).mtime.getTime();
					if (found == null || modified > time) {
						found = child;
						time = modified;
					}
				} else if (entry != "hxnme-graph-query" && entry != "obj" && FileSystem.isDirectory(child))
					walk(child);
			}
		}
		walk(dir);
		return found;
	}
}
