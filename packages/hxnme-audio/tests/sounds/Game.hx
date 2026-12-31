import haxe.io.Bytes;
import haxe.io.BytesOutput;
import hxn.me.Asset;
import hxn.me.Assets;
import hxn.me.Lifecycle;
import hxn.me.ResMut;
import hxn.me.Res;
import hxn.me.Time;
import hxn.me.audio.Audio;
import hxn.me.audio.Bus;
import hxn.me.audio.Music;
import hxn.me.audio.Sound;
import hxn.me.audio.Voice;
import hxn.me.audio.Wave;

/** Plays a sound of 0.25 seconds and music of 1.5 seconds without a device, one step after the other. **/
class Game {
	static var blip:Null<Asset<Sound>>;
	static var theme:Null<Asset<Music>>;
	static var step = 0;
	// The time at the start of the frame in which the step started. The mixer also plays the seconds of that frame.
	static var since = 0.0;
	static var voice = Voice.NONE;
	static var failed = 0;

	@:system(Start)
	static function start(assets:ResMut<Assets>) {
		waves();
		var store:Assets = assets;
		store.load(GameAssets.Blip).then(a -> blip = a, fail);
		store.load(GameAssets.Theme).then(a -> theme = a, fail);
	}

	@:system(Update)
	static function play(audio:ResMut<Audio>, time:Res<Time>, lifecycle:ResMut<Lifecycle>) {
		if (blip == null || theme == null) {
			if (time.elapsed > 20)
				fail(new haxe.Exception("the loads did not finish"));
			return;
		}
		var seconds = time.elapsed - since;
		if (seconds > 10)
			fail(new haxe.Exception('step $step did not finish'));
		switch step {
			case 0:
				expect("the app has no device", audio.silent);
				expect("a sound has its duration", Math.abs(blip.value.duration - 0.25) < 1e-6);
				expect("music has its duration", Math.abs(theme.value.duration - 1.5) < 1e-6);
				audio.setGain(Master, 0);
				voice = audio.play(blip.value);
				var other = audio.play(blip.value, {gain: 0.5, pan: -1, rate: 2, bus: Bus.at(3)});
				expect("two sounds play", audio.plays(voice) && audio.plays(other) && audio.playing == 2);
				expect("a sound without a free voice does not play", audio.play(blip.value) == Voice.NONE);
				audio.stop(other);
				expect("a stopped sound frees its voice", !audio.plays(other) && audio.playing == 1);
				var next = audio.play(blip.value);
				audio.stop(other);
				expect("an old voice does not stop the next sound", other != next && audio.plays(next));
				audio.stop(next);
				expect("the methods accept no voice", !audio.plays(Voice.NONE));
				audio.setVoiceGain(Voice.NONE, 1);
				advance(time);
			case 1 if (!audio.plays(voice)):
				expect("a sound ends by itself", seconds > 0.2 && seconds < 2 && audio.playing == 0);
				expect("a muted app makes no sound", audio.output.metrics().peak == 0);
				audio.setGain(Master, 1);
				voice = audio.play(blip.value, {looping: true});
				advance(time);
			case 2 if (seconds > 0.6):
				expect("a looping sound plays on", audio.plays(voice));
				expect("the sound is heard", audio.output.metrics().peak > 0.3);
				audio.stopSounds();
				expect("stopSounds stops it", !audio.plays(voice) && audio.playing == 0);
				audio.playMusic(theme.value, {looping: false});
				expect("the music plays", audio.musicPlays);
				advance(time);
			case 3 if (!audio.musicPlays):
				expect("music ends by itself", seconds > 1.4 && seconds < 3);
				audio.playMusic(theme.value);
				advance(time);
			case 4 if (seconds > 2):
				expect("looping music plays on", audio.musicPlays && voices(audio) == 1);
				expect("the music never waits for samples", audio.output.metrics().starvedFrames == haxe.Int64.ofInt(0));
				audio.playMusic(theme.value, {fade: 2});
				advance(time);
			case 5 if (seconds > 0.2):
				expect("both pieces play during a fade", audio.musicPlays && voices(audio) == 2);
				advance(time);
			case 6 if (seconds > 2.5):
				expect("the music before ends after the fade", audio.musicPlays && voices(audio) == 1);
				audio.stopMusic(0.2);
				expect("fading music does not count as playing", !audio.musicPlays);
				advance(time);
			case 7 if (seconds > 0.5):
				expect("the music is gone after its fade", voices(audio) == 0);
				voice = audio.play(blip.value);
				blip.release();
				expect("a voice outlives its asset", audio.plays(voice));
				audio.pause();
				advance(time);
			case 8 if (seconds > 0.5):
				expect("a paused sound waits", audio.plays(voice));
				audio.resume();
				advance(time);
			case 9 if (!audio.plays(voice)):
				expect("it ends after the pause", audio.playing == 0);
				var wrong = try {
					audio.setGain(Bus.at(8), 1);
					false;
				} catch (e:haxe.Exception) true;
				expect("a bus that does not exist throws", wrong);
				theme.release();
				if (failed > 0)
					fail(new haxe.Exception('$failed checks failed'));
				Sys.println("Audio checks passed");
				lifecycle.quit();
			case _:
		}
	}

	// Reads one frame of each sample format, and files that are not WAV files.
	static function waves() {
		expect("8-bit samples", near(sample(1, 8, [0xC0]), 0.5));
		expect("16-bit samples", near(sample(1, 16, [0x00, 0xC0]), -0.5));
		expect("24-bit samples", near(sample(1, 24, [0, 0, 0x40]), 0.5));
		expect("32-bit samples", near(sample(1, 32, [0, 0, 0, 0xC0]), -0.5));
		expect("float samples", near(sample(3, 32, [0, 0, 0, 0x3F]), 0.5));
		expect("a text file is not a sound", refuses(Bytes.ofString("this is not a WAV file")));
		expect("a compressed WAV file is refused", refuses(file(2, 4, [0])));
	}

	static function sample(encoding:Int, bits:Int, data:Array<Int>):Float {
		var wave = new Wave(file(encoding, bits, data));
		var out = Bytes.alloc(4);
		wave.read(0, 1, out, 0);
		return out.getFloat(0);
	}

	static function file(encoding:Int, bits:Int, data:Array<Int>):Bytes {
		var out = new BytesOutput();
		out.writeString("RIFF");
		out.writeInt32(36 + data.length);
		out.writeString("WAVEfmt ");
		out.writeInt32(16);
		out.writeUInt16(encoding);
		out.writeUInt16(1);
		out.writeInt32(8000);
		out.writeInt32(8000 * bits >> 3);
		out.writeUInt16(bits >> 3);
		out.writeUInt16(bits);
		out.writeString("data");
		out.writeInt32(data.length);
		for (b in data)
			out.writeByte(b);
		return out.getBytes();
	}

	static function refuses(bytes:Bytes):Bool
		return try {
			new Wave(bytes);
			false;
		} catch (e:haxe.Exception) true;

	static function near(a:Float, b:Float):Bool
		return Math.abs(a - b) < 1e-6;

	// The voices that the mixer had at its last step.
	static function voices(audio:Audio):Int
		return audio.output.metrics().activeVoices;

	static function advance(time:Res<Time>) {
		step++;
		since = time.elapsed - time.delta;
	}

	static function expect(name:String, ok:Bool) {
		if (!ok)
			failed++;
		Sys.println('$name: ${ok ? "yes" : "no"}');
	}

	static function fail(e:haxe.Exception) {
		Sys.println(e.message);
		Sys.exit(1);
	}
}
