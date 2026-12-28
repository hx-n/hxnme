package hxn.me.tween;

import hxn.me.entities.Entity;

/**
	`TweenFinished` is the event of a `tweens.to` call whose tweens reached
	their values and repeat no more. Systems read the events with
	`Res<Events<TweenFinished>>`, after `hxn.me.tween.TweenSystems`.
**/
class TweenFinished {
	/** The entity whose values the tweens animated. **/
	public final entity:Entity;

	/** The path of the component that the tweens animated, such as `hxn.me.entities.Transform`. **/
	public final component:String;

	public function new(entity:Entity, component:String) {
		this.entity = entity;
		this.component = component;
	}
}
