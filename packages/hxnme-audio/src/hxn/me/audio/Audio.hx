package hxn.me.audio;

import haxe.io.Bytes;
import hxn.audio.AudioBus;
import hxn.audio.AudioDeviceEvent;
import hxn.audio.AudioOutput;
import hxn.audio.AudioState;
import hxn.audio.AudioVoice;
import hxn.me.Project;

/**
	`Audio` plays the sounds and the music of the app. Systems take it as
	`ResMut<Audio>`:

	```haxe
	audio.play(coin.value, {gain: 0.6});
	audio.playMusic(theme.value, {fade: 2});
	audio.setGain(Music, 0.4);
	```

	`Audio` owns every voice of the mixer, and releases each one after it
	ends. `audio.voices` in `hxnme.toml` sets the number of sounds that can
	play at a time, 64 by default.

	The app runs without sound if it has no audio device, or if
	`audio.device` in `hxnme.toml` is false. The sounds then play into nothing
	at the speed of the app's clock, so the code that waits for one works the
	same.
**/
class Audio {
	// The voices of the mixer that music uses: the track that plays, and those that fade out.
	static inline final TRACKS = 8;
	// Voices that the app stopped keep their place in the mixer for a moment.
	static inline final SPARE = 16;
	// The frames of one step of the mixer without a device.
	static inline final SILENT = 256;
	// The seconds between two looks at the state of the device.
	static inline final WATCH = 0.25;

	/** The output of hxn-audio, for what `Audio` does not cover, such as its metrics. Do not close it. **/
	public final output:AudioOutput;

	/** True if the sounds play into nothing, because the app has no audio device. **/
	public final silent:Bool;

	/** The number of sounds that play. It does not count the music. **/
	public var playing(default, null) = 0;

	final rate:Int = Project.integer("audio.rate", 48000);
	final voices:Array<Null<AudioVoice>> = [];
	final generations:Array<Int> = [];
	final free:Array<Int> = [];
	final buses:Array<AudioBus> = [];
	final tracks:Array<Track> = [];
	final nothing:Null<Bytes>;
	// The frames that the clock is ahead of the mixer without a device.
	var owed = 0.0;
	var untilWatch = 0.0;
	var asleep = false;
	var paused = false;
	// True while a browser waits for a click or a key before it plays sound.
	var blocked = false;
	#if !(wasm || emscripten)
	// True after the device went away, until another one opens.
	var lost = false;
	#end

	public function new() {
		var size = Project.integer("audio.voices", 64);
		if (size < 1 || size + TRACKS + SPARE > 512)
			throw 'audio.voices in hxnme.toml is $size: use 1 to ${512 - TRACKS - SPARE}';
		var count = Project.integer("audio.buses", 8);
		if (count < 3 || count > 64)
			throw 'audio.buses in hxnme.toml is $count: use 3 to 64';
		var opened:Null<AudioOutput> = null;
		if (Project.flag("audio.device", true))
			try {
				opened = new AudioOutput({sampleRate: rate, voices: size + TRACKS + SPARE, buses: count});
			} catch (e:haxe.Exception)
				hxn.Log.warn('the app plays no sound: ${e.message}', "hxnme.audio");
		silent = opened == null;
		output = opened != null ? opened : AudioOutput.offline({sampleRate: rate, voices: size + TRACKS + SPARE, buses: count});
		nothing = silent ? Bytes.alloc(SILENT * 2 * 4) : null;
		for (i in 0...count)
			buses.push(output.bus(i));
		for (i in 0...size) {
			voices.push(null);
			generations.push(0);
			free.push(size - 1 - i);
		}
	}

	/**
		Plays `sound`, and returns its voice. If every voice is in use, it plays
		nothing and returns `Voice.NONE`, which the other methods accept. A
		browser plays no sound before the first click or key. Until then, only
		looping sounds play, and they start with that click.
	**/
	public function play(sound:Sound, ?options:SoundOptions):Voice {
		var chosen:SoundOptions = options != null ? options : {};
		check(chosen.bus);
		if (free.length == 0 || (blocked && !chosen.looping))
			return Voice.NONE;
		var voice = output.play(sound.buffer, {
			bus: chosen.bus.index,
			gain: chosen.gain,
			pan: chosen.pan,
			rate: chosen.rate,
			looping: chosen.looping
		});
		var slot:Int = cast free.pop();
		voices[slot] = voice;
		playing++;
		return Voice.make(slot, generations[slot]);
	}

	/** Stops the sound of `voice`. **/
	public function stop(voice:Voice):Void {
		var held = find(voice);
		if (held != null)
			release(voice.slot(), held);
	}

	/** Returns whether the sound of `voice` still plays. **/
	public function plays(voice:Voice):Bool {
		var held = find(voice);
		return held != null && !held.finished();
	}

	/** Sets the loudness of a sound that plays, from 0 to 16. **/
	public function setVoiceGain(voice:Voice, gain:Float):Void {
		var held = find(voice);
		if (held != null)
			held.setGain(gain);
	}

	/** Moves a sound that plays between the speakers, from -1 for the left to 1 for the right. **/
	public function setVoicePan(voice:Voice, pan:Float):Void {
		var held = find(voice);
		if (held != null)
			held.setPan(pan);
	}

	/** Sets the speed and the pitch of a sound that plays, from 0.01 to 8. **/
	public function setVoiceRate(voice:Voice, rate:Float):Void {
		var held = find(voice);
		if (held != null)
			held.setRate(rate);
	}

	/** Stops every sound. The music plays on. **/
	public function stopSounds():Void
		for (slot in 0...voices.length) {
			var held = voices[slot];
			if (held != null)
				release(slot, held);
		}

	/**
		Plays `music` in place of the music that plays now. With a `fade`, the
		music before it gets quieter over the same seconds, and then stops.
	**/
	public function playMusic(music:Music, ?options:MusicOptions):Void {
		var chosen:MusicOptions = options != null ? options : {};
		check(chosen.bus);
		stopMusic(chosen.fade);
		// Drops the oldest track when more fade out at a time than the mixer has room for.
		if (tracks.length == TRACKS)
			tracks.shift().close();
		tracks.push(new Track(output, music.wave, chosen));
	}

	/** Stops the music, after it gets quieter over `fade` seconds. **/
	public function stopMusic(fade:Float = 0):Void {
		var i = tracks.length;
		while (i-- > 0)
			if (fade > 0) {
				if (!tracks[i].ending())
					tracks[i].end(fade);
			} else {
				tracks[i].close();
				tracks.splice(i, 1);
			}
	}

	/** True while music plays. It is false while the last music fades out. **/
	public var musicPlays(get, never):Bool;

	function get_musicPlays():Bool
		return tracks.length > 0 && !tracks[tracks.length - 1].ending();

	/** Sets the loudness of everything on `bus`, from 0 to 16. `setGain(Master, 0)` mutes the app. **/
	public function setGain(bus:Bus, gain:Float):Void {
		check(bus);
		buses[bus.index].setGain(gain);
	}

	/** Lets only the frequencies below `hertz` of `bus` through, such as for sound under water. 0 turns the filter off. **/
	public function setLowpass(bus:Bus, hertz:Float):Void {
		check(bus);
		buses[bus.index].setLowpass(hertz);
	}

	/** Mixes `bus` into `into` instead of `Master`, so that the gain and the effects of `into` apply to it too. **/
	public function route(bus:Bus, into:Bus):Void {
		check(bus);
		check(into);
		buses[bus.index].routeTo(buses[into.index]);
	}

	/** Pauses the sounds and the music, such as for a pause menu. **/
	public function pause():Void {
		paused = true;
		hold();
	}

	/** Continues the sounds and the music after `pause`. **/
	public function resume():Void {
		paused = false;
		hold();
	}

	// Pauses the output while the app is in the background, and keeps the pause of the app.
	@:allow(hxn.me.audio) function sleep(asleep:Bool):Void {
		this.asleep = asleep;
		hold();
	}

	function hold():Void
		if (!silent)
			try {
				if (asleep || paused)
					output.pause();
				else
					output.resume();
			} catch (e:haxe.Exception)
				hxn.Log.warn('the audio device does not ${asleep || paused ? "pause" : "resume"}: ${e.message}', "hxnme.audio");

	// Stops everything, and closes the buses and the output.
	@:allow(hxn.me.audio) function close():Void {
		stopSounds();
		stopMusic();
		for (bus in buses)
			bus.close();
		output.close();
	}

	@:allow(hxn.me.audio) function update(seconds:Float):Void {
		if (!paused) {
			var i = tracks.length;
			while (i-- > 0)
				if (!tracks[i].update(seconds)) {
					tracks[i].close();
					tracks.splice(i, 1);
				}
			if (silent) {
				owed += seconds * rate;
				while (owed >= SILENT) {
					output.render(cast nothing);
					owed -= SILENT;
				}
			}
		}
		if (playing > 0)
			for (slot in 0...voices.length) {
				var held = voices[slot];
				if (held != null && held.finished())
					release(slot, held);
			}
		if (!silent) {
			untilWatch -= seconds;
			if (untilWatch <= 0) {
				untilWatch = WATCH;
				watch();
			}
		}
	}

	// Opens the default device again after the device that played went away. The mixer keeps its voices.
	function watch():Void {
		var metrics = output.metrics();
		#if (wasm || emscripten)
		blocked = metrics.state == AudioState.Suspended && !asleep && !paused;
		#else
		if (metrics.event == AudioDeviceEvent.Unavailable || metrics.event == AudioDeviceEvent.Error || metrics.state == AudioState.Error)
			lost = true;
		if (!lost)
			return;
		try {
			output.selectDevice("");
			lost = false;
			if (asleep || paused)
				hold();
		} catch (e:haxe.Exception)
			hxn.Log.debug('no audio device to play on: ${e.message}', "hxnme.audio");
		#end
	}

	inline function find(voice:Voice):Null<AudioVoice>
		return voice != Voice.NONE && generations[voice.slot()] == voice.generation() ? voices[voice.slot()] : null;

	function release(slot:Int, held:AudioVoice):Void {
		held.close();
		voices[slot] = null;
		generations[slot] = generations[slot] == Voice.MAX_GENERATION ? 0 : generations[slot] + 1;
		free.push(slot);
		playing--;
	}

	function check(bus:Bus):Void
		if (bus.index < 0 || bus.index >= buses.length)
			throw 'the mixer has no bus ${bus.index}: audio.buses in hxnme.toml sets the number of buses';
}
