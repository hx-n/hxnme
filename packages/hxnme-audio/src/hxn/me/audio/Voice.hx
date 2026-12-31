package hxn.me.audio;

/**
	`Voice` identifies one sound that plays. `Audio.play` returns it, and the
	methods of `Audio` take it to change or stop the sound. It is a number, so
	apps copy it freely and release nothing: `Audio` owns the voice of the
	mixer. The low 10 bits hold the slot of the voice, and the other bits hold
	the slot's generation. After the sound ends, the slot gets the next
	generation, so the old `Voice` no longer refers to anything.
**/
abstract Voice(Int) {
	/** The value that refers to no sound. **/
	public static inline final NONE:Voice = new Voice(-1);

	static inline final SLOT_BITS = 10;

	/** The largest number of slots. **/
	@:allow(hxn.me.audio) static inline final MAX_SLOTS = 1 << SLOT_BITS;

	/** The last generation of a slot. The one after it is 0. **/
	@:allow(hxn.me.audio) static inline final MAX_GENERATION = (1 << (31 - SLOT_BITS)) - 1;

	inline function new(value:Int)
		this = value;

	@:allow(hxn.me.audio) static inline function make(slot:Int, generation:Int):Voice
		return new Voice(slot | (generation << SLOT_BITS));

	@:allow(hxn.me.audio) inline function slot():Int
		return this & (MAX_SLOTS - 1);

	@:allow(hxn.me.audio) inline function generation():Int
		return this >> SLOT_BITS;
}
