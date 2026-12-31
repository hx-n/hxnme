package hxn.me.audio;

/**
	`Bus` is a channel of the mixer. Each sound and each piece of music plays
	on a bus, and `Audio` sets the gain and the effects of a whole bus. Every
	bus mixes into `Master`. `audio.buses` in `hxnme.toml` sets the number of
	buses, 8 by default. Apps name buses of their own with `Bus.at`:

	```haxe
	static inline final VOICES = Bus.at(3);
	```
**/
enum abstract Bus(Int) {
	/** The bus that every other bus mixes into. **/
	var Master = 0;

	/** The bus of the music. **/
	var Music = 1;

	/** The bus of the sound effects. **/
	var Sounds = 2;

	inline function new(index:Int)
		this = index;

	/** Returns the bus with `index`. The buses from 3 are free for the app. **/
	public static inline function at(index:Int):Bus
		return new Bus(index);

	/** The index of the bus in the mixer. **/
	public var index(get, never):Int;

	inline function get_index():Int
		return this;
}
