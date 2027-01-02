package hxn.me;

/**
	`AllMut<T>` holds every resource of the app that is a `T`, or an abstract
	over `T`. Plugins take it in a system that updates resources of a kind, of
	which each app has its own:

	```haxe
	@:system(Begin)
	static function read(devices:Res<Devices>, sets:AllMut<InputState>)
		for (set in sets)
			set.update(devices);
	```

	The system reads and writes each of these resources.
**/
@:hxnme.parameter
class AllMut<T> {
	/** The resources, in the order that the systems first take them. **/
	public final items:Array<T>;

	public function new(items:Array<T>)
		this.items = items;

	public inline function iterator():haxe.iterators.ArrayIterator<T>
		return items.iterator();
}
