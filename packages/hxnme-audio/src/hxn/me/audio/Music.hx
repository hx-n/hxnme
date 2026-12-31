package hxn.me.audio;

/**
	`Music` holds the file of a long piece of audio. `Audio.playMusic` streams
	it: each frame converts and sends only the samples that play next, so the
	mixer holds half a second of it. `AssetRef<Music>` fields load it from a
	WAV file. Music that plays keeps its file after the asset closes.
**/
@:assetType(hxn.me.audio.AudioAssets.music)
class Music {
	/** The samples of the file. **/
	public var wave(default, null):Wave;

	/** The seconds that the music plays. **/
	public var duration(get, never):Float;

	inline function get_duration():Float
		return wave.duration;

	public function new(wave:Wave)
		this.wave = wave;

	// Takes the samples of `by`, which play from the next start of the music.
	@:allow(hxn.me.audio) function adopt(by:Music):Void
		wave = by.wave;
}
