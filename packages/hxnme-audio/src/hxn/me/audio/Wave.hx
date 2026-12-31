package hxn.me.audio;

import haxe.io.Bytes;

/**
	`Wave` reads the samples of a WAV file, with one or two channels of 8, 16,
	24 or 32-bit integers, or 32-bit floats. It converts the samples when
	`read` copies them, so that music converts only the part that it plays
	next.
**/
class Wave {
	/** The frames in a second. **/
	public final rate:Int;

	/** 1 for mono or 2 for stereo. **/
	public final channels:Int;

	/** The number of frames. Each frame has one sample for each channel. **/
	public final frames:Int;

	final bytes:Bytes;
	final start:Int;
	// The bytes of one sample.
	final width:Int;
	final float:Bool;

	/** Reads the header of the file. It throws if the file is not a WAV file that `Wave` can read. **/
	public function new(bytes:Bytes) {
		if (bytes.length < 12 || bytes.getString(0, 4) != "RIFF" || bytes.getString(8, 4) != "WAVE")
			throw new haxe.Exception("not a WAV file");
		var at = 12;
		var encoding = 0, channels = 0, rate = 0, bits = 0, start = -1, length = 0;
		while (at + 8 <= bytes.length && start < 0) {
			var id = bytes.getString(at, 4);
			var size = bytes.getInt32(at + 4);
			at += 8;
			// Files that a recorder did not finish give a wrong size for their samples.
			if (size < 0 || size > bytes.length - at)
				size = bytes.length - at;
			if (id == "fmt " && size >= 16) {
				encoding = bytes.getUInt16(at);
				channels = bytes.getUInt16(at + 2);
				rate = bytes.getInt32(at + 4);
				bits = bytes.getUInt16(at + 14);
				// The extensible format keeps the encoding at the start of its identifier.
				if (encoding == 0xFFFE && size >= 26)
					encoding = bytes.getUInt16(at + 24);
			} else if (id == "data") {
				start = at;
				length = size;
			}
			// Chunks start at even offsets.
			at += size + (size & 1);
		}
		if (start < 0 || encoding == 0)
			throw new haxe.Exception("the WAV file has no samples");
		if (channels != 1 && channels != 2)
			throw new haxe.Exception('the WAV file has $channels channels: use mono or stereo');
		float = encoding == 3;
		if (!(float && bits == 32) && !(encoding == 1 && (bits == 8 || bits == 16 || bits == 24 || bits == 32)))
			throw new haxe.Exception('the WAV file has $bits-bit samples in encoding $encoding: use 8, 16, 24 or 32-bit PCM, or 32-bit float');
		this.bytes = bytes;
		this.start = start;
		this.channels = channels;
		this.rate = rate;
		width = bits >> 3;
		frames = Std.int(length / (width * channels));
		if (frames == 0)
			throw new haxe.Exception("the WAV file has no samples");
	}

	/** The seconds that the file plays. **/
	public var duration(get, never):Float;

	inline function get_duration():Float
		return frames / rate;

	/** Copies `count` frames from the frame `from` to the byte `at` of `into`, as interleaved 32-bit floats. **/
	public function read(from:Int, count:Int, into:Bytes, at:Int):Void {
		var samples = count * channels;
		var source = start + from * channels * width;
		if (float) {
			into.blit(at, bytes, source, samples * 4);
			return;
		}
		switch width {
			case 1:
				for (i in 0...samples)
					into.setFloat(at + i * 4, (bytes.get(source + i) - 128) / 128);
			case 2:
				for (i in 0...samples) {
					var v = bytes.getUInt16(source + i * 2);
					into.setFloat(at + i * 4, (v >= 0x8000 ? v - 0x10000 : v) / 32768);
				}
			case 3:
				for (i in 0...samples) {
					var o = source + i * 3;
					var v = bytes.get(o) | (bytes.get(o + 1) << 8) | (bytes.get(o + 2) << 16);
					into.setFloat(at + i * 4, (v >= 0x800000 ? v - 0x1000000 : v) / 8388608);
				}
			case _:
				for (i in 0...samples)
					into.setFloat(at + i * 4, bytes.getInt32(source + i * 4) / 2147483648.0);
		}
	}
}
