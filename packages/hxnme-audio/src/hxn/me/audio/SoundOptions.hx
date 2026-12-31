package hxn.me.audio;

/** `SoundOptions` sets how `Audio.play` plays a sound. Each field is optional. **/
@:structInit
class SoundOptions {
	/** The loudness, from 0 to 16. 1 plays the samples as they are. **/
	public var gain:Float = 1;

	/** The place between the speakers, from -1 for the left to 1 for the right. **/
	public var pan:Float = 0;

	/** The speed, from 0.01 to 8. It also changes the pitch: 2 is one octave higher. **/
	public var rate:Float = 1;

	/** True to repeat the sound until `Audio.stop`. **/
	public var looping:Bool = false;

	/** The bus that the sound plays on. **/
	public var bus:Bus = Sounds;
}
