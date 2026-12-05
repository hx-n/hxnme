package hxn.me.cli;

import haxe.io.Bytes;
import haxe.io.Path;
import hxn.cli.Failure;
import hxn.me.dev.Update;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import sys.net.Host;
import sys.thread.Deque;
import sys.thread.Thread;

/**
	`IosDev` runs an app in the booted iOS simulator, and gives it each change. A warm
	Haxe compile, as `Dev` makes, checks each change first. The running app gets changes
	through `hxn.me.dev.Session`, whose socket reaches this command on the loopback
	address, which the simulator shares with the Mac.

	When Ash takes `--dev` for the simulator, the app holds the Ash VM, as `ash
	--hot-reload` does on the desktop. The app then gets new bytecode with its changed
	assets, writes it over its program file and loads it. A change that Ash refuses
	restarts the app, which then runs the bytecode it got last. With another Ash, the app
	is native code built ahead of time, and a code change builds the app with `hxn build`,
	installs it again and restarts it. A change to `hxnme.toml`, the program file or an
	asset that the code embeds always builds and installs the app again.
**/
class IosDev {
	final watch:Dev;
	var triple = "";
	var bundle = "";
	// Whether the app holds the Ash VM, so that it loads new bytecode in place.
	var reloads = false;
	// The bytecode of the warm compile that the app runs, or null if that is not known.
	var installed:Null<Bytes>;
	// Gets the reason each time that Ash in the app refuses a reload.
	final refusals = new Deque<String>();
	// The assets that changed after the install, which the installed app has from before.
	final since:Array<String> = [];
	// Prints the app's output while it runs. The app ends when this process ends.
	var console:Null<Process>;
	// Gets the number of each launch after its app ended.
	final ended = new Deque<Int>();
	var launches = 0;
	var running = false;

	static function main() {
		var args = Sys.args();
		var dev = new IosDev(args[0], args[1]);
		try
			dev.run()
		catch (failure:haxe.Exception) {
			dev.stop();
			Sys.stderr().writeString(failure.message + "\n");
			Sys.exit(1);
		}
	}

	/** Runs the iOS development command on Ash, as the desktop development command does. **/
	public static function launch(file:String, ash:String, cwd:String, root:String):Int {
		if (Sys.systemName() != "Mac")
			throw new Failure("hxn me dev ios runs on macOS, in the simulator of Xcode.");
		var full = Path.normalize(Path.isAbsolute(file) ? file : Path.join([cwd, file]));
		if (!FileSystem.exists(full))
			throw new Failure('$full does not exist');
		var out = Path.join([Path.directory(full), "bin", Path.withoutExtension(Path.withoutDirectory(full)), "dev-ios"]);
		FileSystem.createDirectory(out);
		var tool = Path.join([out, "dev.hl"]);
		var compile = Sys.command("haxe", [
			"-lib", "hxn", "-cp", Path.join([root, "tools"]), "-cp", Path.join([root, "src"]), "-main", "hxn.me.cli.IosDev", "-hl", tool
		]);
		var command = [for (word in ~/\s+/g.split(ash)) if (word != "") word];
		if (command.length == 0)
			throw new Failure("The Ash command is empty.");
		return compile != 0 ? compile : Sys.command(command[0], command.slice(1).concat([tool, full, ash]));
	}

	function new(file:String, ash:String) {
		watch = new Dev(file, ash, "dev-ios");
		watch.opening = () -> assetFiles(since);
	}

	function run():Void {
		Sys.setCwd(watch.directory);
		var booted = call("xcrun", ["simctl", "list", "devices", "booted"]);
		if (booted.status != 0 || booted.output.indexOf("(Booted)") < 0)
			throw new Failure("No iOS simulator is booted. Start one in Simulator, or with xcrun simctl boot <device>.");
		triple = StringTools.trim(call("uname", ["-m"]).output) == "arm64" ? "aarch64-apple-ios-sim" : "x86_64-apple-ios";
		reloads = takesDev();
		if (!reloads)
			Dev.say("this Ash makes no development app for the iOS simulator, so each code change builds, installs and starts the app again.");
		watch.listener.bind(new Host("127.0.0.1"), 0);
		watch.listener.listen(1);
		// The hook compiles this address into the app, which gets no environment from this command.
		Sys.putEnv("HXNME_DEV", '127.0.0.1:${watch.listener.host().port}');
		arguments();
		var before = watch.snapshot();
		if (watch.compile())
			deploy(null);
		while (true) {
			Sys.sleep(Dev.INTERVAL);
			watch.exchange();
			var refused = refusals.pop(false);
			if (refused != null)
				restart('Ash cannot reload this change ($refused)');
			else if (watch.asked != null)
				restart(watch.asked);
			var launch = ended.pop(false);
			while (launch != null) {
				if (launch == launches && running) {
					running = false;
					Dev.say("the app ended. It starts again after the next change.");
				}
				launch = ended.pop(false);
			}
			var now = watch.snapshot();
			if (Dev.difference(before, now).length == 0)
				continue;
			while (true) {
				Sys.sleep(Dev.SETTLE);
				var later = watch.snapshot();
				if (Dev.difference(now, later).length == 0)
					break;
				now = later;
			}
			var changed = Dev.difference(before, now);
			before = now;
			apply(changed);
		}
	}

	function apply(changed:Array<String>) {
		for (path in changed)
			if (!watch.uncompiled.contains(path))
				watch.uncompiled.push(path);
		var assets = watch.assets() + "/";
		var changedAssets = [
			for (path in changed)
				if (StringTools.startsWith(path, assets)) path.substr(assets.length)
		];
		var changedFiles = [
			for (path in changed)
				if (Path.extension(path) != "hx" && !StringTools.startsWith(path, assets)) path
		];
		if (changedFiles.length > 0)
			try
				arguments()
			catch (failure:Failure) {
				Dev.say(failure.message);
				return;
			}
		if (!watch.compile())
			return;
		var code = File.getBytes(Path.join([watch.built, "main.hl"]));
		if (changedFiles.length > 0)
			deploy('${watch.relative(changedFiles)} changed');
		else if (reloads && bundle != "" && watch.embedded(changedAssets).length == 0) {
			note(changedAssets);
			if (running)
				update(changedAssets);
			else {
				// The app runs the code it got last, so it gets the new code. It starts with every asset that changed after the install.
				Dev.say("the app starts again with the changes.");
				start();
				update([]);
			}
		} else if (watch.embedded(changedAssets).length > 0)
			deploy('${watch.embedded(changedAssets).join(", ")} changed');
		else if (installed == null || code.compare(installed) != 0)
			deploy("the code changed");
		else {
			note(changedAssets);
			if (running)
				send(changedAssets);
			else {
				// The installed app has the code. It starts with every asset that changed after the install.
				Dev.say("the app starts again with the changed assets.");
				start();
			}
		}
	}

	function arguments() {
		watch.arguments = Tool.arguments(watch.directory, watch.hxml, watch.built, false, triple);
		// `hxn.Bind.lib` selects each library's native file for the triple, as in `hxn build`.
		watch.arguments.haxe.push(["-D", 'hxn_triple=$triple']);
	}

	// Adds `assets` to the assets that changed after the install.
	function note(assets:Array<String>) {
		for (path in assets)
			if (!since.contains(path))
				since.push(path);
	}

	// Gives the app the bytecode of the warm compile if it differs from the code that the
	// app runs, and the files of `assets`. The app gets them when it is connected.
	function update(assets:Array<String>) {
		var code = File.getBytes(Path.join([watch.built, "main.hl"]));
		var program = installed == null || code.compare(installed) != 0 ? code : null;
		var files = assetFiles(assets);
		if (program == null && !files.keys().hasNext())
			return;
		if (program != null)
			installed = program;
		watch.updates.push(new Update(false, files, program));
		watch.exchange();
	}

	// Starts the app again. It starts with every asset that changed after the install.
	function restart(why:String) {
		Dev.say('$why, so the app restarts.');
		start();
	}

	// Returns the files of `assets` that the warm compile wrote, by their path in the assets.
	function assetFiles(assets:Array<String>):Map<String, Bytes> {
		var files = new Map<String, Bytes>();
		for (path in assets) {
			var file = Path.join([watch.built, "assets", path]);
			if (FileSystem.exists(file))
				files.set(path, File.getBytes(file));
		}
		return files;
	}

	// Gives the app the files of `assets` that the warm compile wrote. The app gets them when it is connected.
	function send(assets:Array<String>) {
		var files = assetFiles(assets);
		if (!files.keys().hasNext())
			return;
		watch.updates.push(new Update(false, files));
		watch.exchange();
	}

	// Builds the app with `hxn build`, installs it, and starts it again.
	function deploy(why:Null<String>) {
		Dev.say(why == null ? 'building the app for $triple' : '$why, so the app builds, installs and starts again.');
		var code = File.getBytes(Path.join([watch.built, "main.hl"]));
		var from = Sys.time();
		var built = build();
		if (built == null) {
			Dev.say("the build failed, and the app stays as it is.");
			return;
		}
		Dev.say('built the app in ${Math.round((Sys.time() - from) * 10) / 10} s');
		var install = call("xcrun", ["simctl", "install", "booted", built.app]);
		if (install.status != 0) {
			Sys.print(install.output);
			Dev.say("the app does not install.");
			return;
		}
		bundle = built.bundle;
		since.resize(0);
		if (!reloads) {
			installed = code;
			start();
			return;
		}
		// An app that holds the Ash VM keeps the bytecode it got last while the installed app
		// carries the same program as before, so it gets the code of this compile in any case.
		installed = null;
		start();
		update([]);
	}

	// Stops the app if it runs, and starts the installed app with its output in this terminal.
	function start() {
		end();
		call("xcrun", ["simctl", "terminate", "booted", bundle]);
		if (watch.channel != null)
			watch.channel.close();
		watch.channel = null;
		watch.updates.resize(0);
		watch.asked = null;
		while (refusals.pop(false) != null) {}
		var launch = ++launches;
		var process = new Process("xcrun", ["simctl", "launch", "--console-pty", "booted", bundle]);
		console = process;
		running = true;
		// simctl prints the bundle and the process id first, and then the app's output.
		var first = '$bundle: ';
		Thread.create(() -> {
			try
				while (true) {
					var line = process.stdout.readLine();
					if (StringTools.startsWith(line, first))
						continue;
					Sys.stdout().writeString(line + "\n");
					Sys.stdout().flush();
					if (Dev.REFUSAL.match(line))
						refusals.add(Dev.REFUSAL.matched(1));
				}
			catch (_:haxe.Exception) {}
			ended.add(launch);
		});
		Thread.create(() -> {
			try {
				var errors = process.stderr.readAll().toString();
				if (errors != "")
					Sys.stderr().writeString(errors);
			} catch (_:haxe.Exception) {}
		});
	}

	// Runs `hxn build` for the simulator, and returns the app and the bundle identifier that it printed.
	function build():Null<{app:String, bundle:String}> {
		var process = new Process("hxn", [
			"build", "hl", Path.withoutDirectory(watch.hxml), "--target", triple, "--ash",
			watch.ash.join(" ") + (reloads && !watch.ash.contains("--dev") ? " --dev" : "")
		]);
		var errors = new Deque<String>();
		Thread.create(() -> errors.add(process.stderr.readAll().toString()));
		var output = process.stdout.readAll().toString();
		var status = process.exitCode();
		var error = errors.pop(true);
		process.close();
		var app = ~/The app for iOS is (\S+\.app)\. /;
		var launch = ~/simctl launch --console-pty booted (\S+)/;
		if (status != 0 || !app.match(output) || !launch.match(output)) {
			Sys.print(output + error);
			return null;
		}
		return {app: app.matched(1), bundle: launch.matched(1)};
	}

	// Returns whether the Ash command builds an app for the simulator that holds the Ash VM.
	// Its help lists the targets of `--dev`.
	function takesDev():Bool {
		var help = try call(watch.ash[0], ["--help"]).output catch (_:haxe.Exception) "";
		var start = help.indexOf("--dev\n");
		if (start < 0)
			return false;
		var next = ~/\n\s{2,6}--[a-z]/;
		var section = next.matchSub(help, start + 6) ? help.substring(start, next.matchedPos().pos) : help.substr(start);
		return section.indexOf(triple) >= 0;
	}

	// Ends the process that prints the app's output, which also ends the app.
	function end() {
		if (console == null)
			return;
		console.kill();
		console.close();
		console = null;
	}

	// Runs `command` with `args`, and returns its status and its output.
	function call(command:String, args:Array<String>):{status:Int, output:String} {
		var process = new Process(command, args);
		var errors = new Deque<String>();
		Thread.create(() -> errors.add(process.stderr.readAll().toString()));
		var output = process.stdout.readAll().toString();
		var status = process.exitCode();
		output += errors.pop(true);
		process.close();
		return {status: status, output: output};
	}

	function stop() {
		end();
		watch.compiler.close();
	}
}
