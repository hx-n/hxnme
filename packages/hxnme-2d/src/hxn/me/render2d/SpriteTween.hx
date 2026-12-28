package hxn.me.render2d;

/**
	`SpriteTween` gives the values that `Sprites.tween` moves a sprite to.
	Each value that it leaves out stays as it is. Texts tween `x`, `y`,
	`color` and `alpha`.
**/
typedef SpriteTween = {
	/** The x coordinate, as `Sprites.move` takes it. **/
	?x:Float,

	/** The y coordinate, as `Sprites.move` takes it. **/
	?y:Float,

	?width:Float,
	?height:Float,

	/** The radians to turn by, from the angle that the sprite has. **/
	?turn:Float,

	/** The color that multiplies the sprite's texture, 0xRRGGBB. **/
	?color:Int,

	?alpha:Float
}
