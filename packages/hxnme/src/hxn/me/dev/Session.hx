package hxn.me.dev;

#if hxnme_dev
import haxe.io.Bytes;
import sys.net.Host;
import sys.net.Socket;

/**
	`Session` connects a running app to `hxn me dev`, which gives its address
	in `HXNME_DEV`, or for Android in `-D hxnme_dev_address`. It takes one update at a time. The assets of the update
	load first, and the code loads in the frame in which they are ready, so
	new code never runs with the assets from before.
**/
@:noCompletion
class Session {
	static var started = false;
	static var channel:Null<Channel>;
	static final updates:Array<Update> = [];
	static var current:Null<Update>;
	static var ready = false;
	// The number of seconds that the app waits for the first update after it connects.
	static inline final WAIT = 10.0;

	/** Holds the files of the first update if it arrived before `Assets` was made. **/
	@:allow(hxn.me) static final opening = new Map<String, Bytes>();

	/** Takes the updates that arrived. The app loop calls it at the start of each frame. `assets` is null if no system takes `Assets`. **/
	public static function frame(assets:Null<Assets>):Void {
		if (!started) {
			started = true;
			connect();
			open(assets);
		}
		if (channel == null)
			return;
		try
			for (message in channel.receive())
				updates.push(Update.read(message))
		catch (_:haxe.Exception)
			channel = null;
		if (current == null && updates.length > 0)
			begin(updates.shift(), assets);
		if (current != null && ready) {
			var update = current;
			current = null;
			if (update.program != null && !replace(update.program))
				return;
			if (update.code)
				hl.Api.checkReload();
		}
	}

	// Writes `program` over the program file in one step, so that Ash never reads a part
	// of it. A restarted app then runs it too. Returns whether it is in place.
	static function replace(program:Bytes):Bool {
		var path = Sys.programPath();
		var next = path + ".next";
		try {
			sys.io.File.saveBytes(next, program);
			sys.FileSystem.rename(next, path);
			return true;
		} catch (error:haxe.Exception) {
			say('the app cannot write its new code to $path: ${error.message}');
			return false;
		}
	}

	static function begin(update:Update, assets:Null<Assets>) {
		current = update;
		ready = false;
		if (assets == null) {
			for (path in update.files.keys())
				restart('$path changed');
			ready = true;
		} else
			assets.update(update.files).then(_ -> ready = true);
	}

	// Waits for the update that the command sends first, and puts its files in place
	// before the app loads an asset. A restarted app then starts with the files that
	// changed, and none of them counts as a change.
	static function open(assets:Null<Assets>) {
		var end = haxe.Timer.stamp() + WAIT;
		while (channel != null && haxe.Timer.stamp() < end) {
			var messages = try channel.receive() catch (_:haxe.Exception) {
				channel = null;
				return;
			}
			if (messages.length == 0) {
				Sys.sleep(0.01);
				continue;
			}
			for (message in messages)
				updates.push(Update.read(message));
			var first = updates[0];
			if (!first.start)
				return;
			updates.shift();
			if (assets != null)
				assets.start(first.files);
			else
				for (path => bytes in first.files)
					opening.set(path, bytes);
			return;
		}
	}

	static function connect() {
		var address = Sys.getEnv("HXNME_DEV");
		#if hxnme_dev_address
		if (address == null)
			address = haxe.macro.Compiler.getDefine("hxnme_dev_address");
		#end
		if (address == null)
			return;
		var parts = address.split(":");
		var socket = new Socket();
		try {
			socket.connect(new Host(parts[0]), Std.parseInt(parts[1]));
			socket.setFastSend(true);
			channel = new Channel(socket);
		} catch (_:haxe.Exception)
			socket.close();
	}

	/** Asks `hxn me dev` to restart the app, because of `reason`. **/
	public static function restart(reason:String):Void
		send("restart " + reason);

	/** Prints `text` as a message of `hxn me dev`. **/
	public static function say(text:String):Void
		send("say " + text);

	static function send(text:String) {
		if (channel == null)
			return;
		try
			channel.send(Bytes.ofString(text))
		catch (_:haxe.Exception)
			channel = null;
	}
}
#end
