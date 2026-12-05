package hxn.me.dev;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;

/** `Update` is what `hxn me dev` sends to the running app after a change. **/
@:noCompletion
class Update {
	/** `code` is true if the app has new code to load. **/
	public final code:Bool;

	/** `files` holds the asset files that changed, by their path in the bundled assets. **/
	public final files:Map<String, Bytes>;

	/**
		`program` holds the new bytecode when the app has to write it over its own program
		file before it loads it, as an app on Android does. It is null when the command
		already put the new bytecode in place.
	**/
	public final program:Null<Bytes>;

	/**
		`start` is true for the update that the command sends first on each connection.
		Its files are the assets that changed after the install, and the app reads them in
		place of the installed files from its first frame.
	**/
	public final start:Bool;

	public function new(code:Bool, files:Map<String, Bytes>, ?program:Bytes, start = false) {
		this.code = code || program != null;
		this.files = files;
		this.program = program;
		this.start = start;
	}

	/** Returns the update as bytes, for `read`. **/
	public function write():Bytes {
		var out = new BytesOutput();
		out.writeByte((code ? 1 : 0) | (program != null ? 2 : 0) | (start ? 4 : 0));
		if (program != null) {
			out.writeInt32(program.length);
			out.write(program);
		}
		for (path => bytes in files) {
			var name = Bytes.ofString(path);
			out.writeInt32(name.length);
			out.write(name);
			out.writeInt32(bytes.length);
			out.write(bytes);
		}
		return out.getBytes();
	}

	/** Returns the update that `write` made `bytes` from. **/
	public static function read(bytes:Bytes):Update {
		var input = new BytesInput(bytes);
		var flags = input.readByte();
		var program = flags & 2 != 0 ? input.read(input.readInt32()) : null;
		var files = new Map<String, Bytes>();
		while (input.position < input.length) {
			var path = input.readString(input.readInt32());
			files.set(path, input.read(input.readInt32()));
		}
		return new Update(flags & 1 != 0, files, program, flags & 4 != 0);
	}
}
