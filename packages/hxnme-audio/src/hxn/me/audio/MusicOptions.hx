package hxn.me.audio;

/** `MusicOptions` sets how `Audio.playMusic` plays music. Each field is optional. **/
@:structInit
class MusicOptions {
	/** The loudness, from 0 to 16. 1 plays the samples as they are. **/
	public var gain:Float = 1;

	/** True to start the music again each time that it ends. **/
	public var looping:Bool = true;

	/** The seconds over which the music gets to its loudness, while the music before it fades out. **/
	public var fade:Float = 0;

	/** The bus that the music plays on. **/
	public var bus:Bus = Music;
}
