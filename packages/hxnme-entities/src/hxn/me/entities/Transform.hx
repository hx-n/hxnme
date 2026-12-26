package hxn.me.entities;

/**
	`Transform` places an entity relative to its parent, or to the world if
	it has no parent: a position, a rotation as a unit quaternion, and a
	scale. Each field is optional, and the default is no move, no rotation
	and a scale of 1. Each entity that gets a `Transform` also gets a
	`GlobalTransform`, which `TransformSystems` sets in each frame.

	For a 2D rotation by `angle` radians, set `qz` to `Math.sin(angle / 2)`
	and `qw` to `Math.cos(angle / 2)`.
**/
@:component
@:requires(hxn.me.entities.GlobalTransform)
typedef Transform = {
	@:optional var x:Single;
	@:optional var y:Single;
	@:optional var z:Single;
	@:optional var qx:Single;
	@:optional var qy:Single;
	@:optional var qz:Single;
	@:optional @:default(1) var qw:Single;
	@:optional @:default(1) var sx:Single;
	@:optional @:default(1) var sy:Single;
	@:optional @:default(1) var sz:Single;
}
