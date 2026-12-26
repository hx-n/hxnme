package hxn.me.entities;

/**
	`GlobalTransform` places an entity in the world, as an affine matrix of
	three columns and a translation. The point `p` of the entity is at
	`X * p.x + Y * p.y + Z * p.z + T` in the world, where `X` is
	(`xx`, `xy`, `xz`), `Y` is (`yx`, `yy`, `yz`), `Z` is (`zx`, `zy`, `zz`)
	and `T` is (`tx`, `ty`, `tz`). `TransformSystems` sets it from the
	`Transform` of the entity and of its parents. Its fields are `Single`,
	so the GPU reads the columns as they are.
**/
@:component
typedef GlobalTransform = {
	@:optional @:default(1) var xx:Single;
	@:optional var xy:Single;
	@:optional var xz:Single;
	@:optional var yx:Single;
	@:optional @:default(1) var yy:Single;
	@:optional var yz:Single;
	@:optional var zx:Single;
	@:optional var zy:Single;
	@:optional @:default(1) var zz:Single;
	@:optional var tx:Single;
	@:optional var ty:Single;
	@:optional var tz:Single;
}
