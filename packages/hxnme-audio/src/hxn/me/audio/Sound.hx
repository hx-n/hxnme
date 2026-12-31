package hxn.me.audio;

import haxe.io.Bytes;
import hxn.audio.AudioBuffer;

/**
	`Sound` holds the samples of a short sound, ready for the mixer. Any
	number of voices can play one sound at a time. `AssetRef<Sound>` fields
	load it from a WAV file, and it closes with the asset. Voices that play it
	then keep its samples until they end.
**/
@:assetType(hxn.me.audio.AudioAssets.sound)
class Sound {
	/** The seconds that the sound plays at a rate of 1. **/
	public var duration(default, null):Float;

	@:allow(hxn.me.audio) var buffer(default, null):AudioBuffer;

	/** Makes a sound from `samples`: interleaved little-endian 32-bit floats, for 1 or 2 `channels`, with `rate` frames a second. **/
	public function new(samples:Bytes, rate:Int, channels:Int) {
		buffer = new AudioBuffer(samples, rate, channels);
		duration = samples.length / (4 * channels * rate);
	}

	/** Releases the samples. An asset does it with its last handle. **/
	public function close():Void
		buffer.close();

	// Takes the samples of `by`, which nothing else holds.
	@:allow(hxn.me.audio) function adopt(by:Sound):Void {
		buffer.close();
		buffer = by.buffer;
		duration = by.duration;
	}
}
