package hxn.me.render2d;

/**
	`SpriteTweenFinished` is the event of a tween of `Sprites` that reached
	its values and repeats no more. Systems read the events with
	`Res<Events<SpriteTweenFinished>>`, after `hxn.me.render2d.SpriteSystems`.
**/
class SpriteTweenFinished {
	/** The sprite or text that the tween moved. **/
	public final sprite:Sprite;

	public function new(sprite:Sprite)
		this.sprite = sprite;
}
