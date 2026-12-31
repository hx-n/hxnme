/** The entity that the input moves. **/
@:component typedef Player = {
	/** The units that the player moves in a second. **/
	@:optional @:default(320) var speed:Float;
}

/** An entity that the player collects. **/
@:component typedef Gem = {
	/** The points that the gem adds to the score. **/
	@:optional @:default(1) var points:Int;
}

/** The score of the game. The level has one entity with it. **/
@:component typedef Score = {
	@:optional var points:Int;
}
