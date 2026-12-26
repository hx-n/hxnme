package hxn.me.entities;

private typedef ParentColumn = ColumnOf<Parent>;
private typedef ChildrenColumn = ColumnOf<Children>;

/**
	`Hierarchy` changes `Parent` and `Children` for `Commands`, and keeps the
	two in step: an entity is in the `Children` of its parent, in the order
	that it got the parent.
**/
class Hierarchy {
	final world:World;
	final parents:Query<Parent>;
	final children:Query<Children>;
	final parentValue = new ParentColumn();
	final childrenValue = new ChildrenColumn();
	final parentId:Int;
	final childrenId:Int;

	public function new(world:World) {
		this.world = world;
		parents = new Query<Parent>(world);
		children = new Query<Children>(world);
		parentId = ParentColumn.componentId();
		childrenId = ChildrenColumn.componentId();
	}

	/** Makes `parent` the parent of `child`. It throws if `child` is `parent` or one of its ancestors. **/
	public function setParent(child:Entity, parent:Entity):Void {
		if (!world.alive(child) || !world.alive(parent))
			return;
		var up = parent;
		while (true) {
			if (up == child)
				throw 'the entity $parent cannot be the parent of $child, because it is $child or one of its descendants';
			if (!parents.contains(up))
				break;
			up = parents.get(up).parent.entity;
		}
		detach(child);
		parentValue.clear();
		world.add(child, parentId, parentValue, parentValue.push(parent));
		if (children.contains(parent)) {
			children.get(parent).children.list.push(child);
		} else {
			childrenValue.clear();
			world.add(parent, childrenId, childrenValue, childrenValue.push([child]));
		}
	}

	/** Returns the parent of `child`, or `Entity.NONE` if it is a root. **/
	public function parentOf(child:Entity):Entity
		return parents.contains(child) ? parents.get(child).parent.entity : Entity.NONE;

	/** Takes the parent from `child`, so that it is a root. **/
	public function removeParent(child:Entity):Void {
		if (world.alive(child))
			detach(child);
	}

	/**
		Despawns `entity`. With `tree`, it despawns its descendants too.
		Without it, each child loses its parent and becomes a root.
	**/
	public function despawn(entity:Entity, tree:Bool):Void {
		if (!world.alive(entity))
			return;
		detach(entity);
		if (children.contains(entity)) {
			var list = children.get(entity).children.list;
			for (child in list) {
				if (tree) {
					despawnBelow(child);
				} else if (world.alive(child)) {
					world.remove(child, parentId);
				}
			}
		}
		world.despawn(entity);
	}

	function despawnBelow(entity:Entity):Void {
		if (!world.alive(entity))
			return;
		if (children.contains(entity))
			for (child in children.get(entity).children.list)
				despawnBelow(child);
		world.despawn(entity);
	}

	// Takes `child` out of the children of its parent, and takes its Parent.
	function detach(child:Entity):Void {
		if (!parents.contains(child))
			return;
		var parent = parents.get(child).parent.entity;
		if (world.alive(parent) && children.contains(parent))
			children.get(parent).children.list.remove(child);
		world.remove(child, parentId);
	}
}
