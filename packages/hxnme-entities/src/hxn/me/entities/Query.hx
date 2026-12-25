package hxn.me.entities;

/**
	`Query<...>` gives a system the entities that have a set of components.
	Each type parameter is a component that the system reads, `Mut<T>` for a
	component that it reads and writes, `With<T>` for a component that the
	entity must have, and `Without<T>` for one that it must not have.

	```haxe
	@:system(Update)
	static function move(moving:Query<Mut<Position>, Velocity>, time:Res<Time>) {
		for (e in moving) {
			e.position.x += e.velocity.x * time.delta;
			e.position.y += e.velocity.y * time.delta;
		}
	}
	```

	Each item of the loop has a field for each component that the query
	reads, named like the type with a lower-case first letter, and the field
	`entity`. The fields of a component read and write its arrays directly.
	The loop allocates nothing for each entity.
**/
@:genericBuild(hxn.me.entities.macro.Queries.build())
class Query<Rest> {}
