package hxn.me.entities;

/**
	`Parent` holds the parent of an entity. `Commands.setParent` and
	`Commands.removeParent` change it, and keep `Children` of the parent in
	step.
**/
@:component typedef Parent = {entity:Entity}
