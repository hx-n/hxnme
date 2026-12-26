package hxn.me.entities;

/**
	`Children` holds the children of an entity, in the order that they got
	their parent. `Commands.setParent` and `Commands.removeParent` change it.
**/
@:component typedef Children = {list:Array<Entity>}
