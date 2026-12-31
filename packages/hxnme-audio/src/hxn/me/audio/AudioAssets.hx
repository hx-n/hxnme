package hxn.me.audio;

import haxe.io.Bytes;
import hxn.Future;
import hxn.me.AssetType;

/**
	`AudioAssets` holds the asset types of the audio plugin. `Sound` and
	`Music` refer to them with `@:assetType`, so `AssetRef<Sound>` and
	`AssetRef<Music>` fields use them.
**/
class AudioAssets {
	/** `sound` decodes a whole WAV file for the mixer. **/
	public static final sound = new AssetType<Sound>("hxnme-audio sound", (bytes, _) -> try {
		var wave = new Wave(bytes);
		var samples = Bytes.alloc(wave.frames * wave.channels * 4);
		wave.read(0, wave.frames, samples, 0);
		Future.resolved(new Sound(samples, wave.rate, wave.channels));
	} catch (e:haxe.Exception) Future.rejected(e), sound -> sound.close(), (sound, by) -> {
		sound.adopt(by);
		true;
	});

	/** `music` keeps the WAV file, and `Audio` decodes it as it plays. **/
	public static final music = new AssetType<Music>("hxnme-audio music", (bytes, _) -> try Future.resolved(new Music(new Wave(bytes))) catch (e:haxe.Exception)
		Future.rejected(e), null, (music, by) -> {
			music.adopt(by);
			true;
		});
}
