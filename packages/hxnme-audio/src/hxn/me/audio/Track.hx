package hxn.me.audio;

import haxe.io.Bytes;
import hxn.audio.AudioOutput;
import hxn.audio.AudioStream;

/** `Track` plays one piece of music. `Audio` owns it, and closes it when `update` returns false. **/
@:allow(hxn.me.audio.Audio)
class Track {
	// The frames of one write to the stream.
	static inline final CHUNK = 1024;

	// The writing buffer of every track, because only one track writes at a time.
	static final chunk = Bytes.alloc(CHUNK * 2 * 4);
	static final monoChunk = Bytes.alloc(CHUNK * 4);

	final wave:Wave;
	final stream:AudioStream;
	final gain:Float;
	final looping:Bool;
	// The next frame of `wave` to send.
	var next = 0;
	var sent = false;
	// The fade, which multiplies the gain and moves by `slope` a second.
	var level:Float;
	var slope:Float;

	function new(output:AudioOutput, wave:Wave, options:MusicOptions) {
		this.wave = wave;
		gain = options.gain;
		looping = options.looping;
		level = options.fade > 0 ? 0 : 1;
		slope = options.fade > 0 ? 1 / options.fade : 0;
		stream = output.stream(wave.rate, wave.channels, Std.int(Math.max(wave.rate / 2, CHUNK * 2)), {bus: options.bus.index, gain: gain * level});
		feed();
	}

	// Fades out over `seconds`, and then ends.
	function end(seconds:Float):Void
		slope = seconds > 0 ? -1 / seconds : Math.NEGATIVE_INFINITY;

	// True while the track fades out.
	inline function ending():Bool
		return slope < 0;

	// Moves the fade by `seconds`, and sends the samples that fit. Returns false after the track ends.
	function update(seconds:Float):Bool {
		if (slope != 0) {
			level += slope * seconds;
			if (!(level > 0) && slope < 0)
				return false;
			if (level >= 1) {
				level = 1;
				slope = 0;
			}
			stream.setGain(gain * level);
		}
		if (stream.finished())
			return false;
		feed();
		return true;
	}

	function feed():Void {
		var bytes = wave.channels == 1 ? monoChunk : chunk;
		while (!sent && (stream.availableFrames() : Int) >= CHUNK) {
			var count = fill(bytes);
			var accepted:Int = stream.write(count == CHUNK ? bytes : bytes.sub(0, count * wave.channels * 4));
			next += accepted;
			if (looping)
				next %= wave.frames;
			else if (next == wave.frames) {
				stream.finish();
				sent = true;
			}
			if (accepted < count)
				return;
		}
	}

	// Fills `bytes` with the samples from `next`, and returns the number of frames. Looping music goes on from its start.
	function fill(bytes:Bytes):Int {
		var from = next, filled = 0;
		while (filled < CHUNK) {
			var count = wave.frames - from;
			if (count > CHUNK - filled)
				count = CHUNK - filled;
			wave.read(from, count, bytes, filled * wave.channels * 4);
			filled += count;
			from += count;
			if (from == wave.frames) {
				if (!looping)
					break;
				from = 0;
			}
		}
		return filled;
	}

	function close():Void {
		stream.stop();
		stream.close();
	}
}
