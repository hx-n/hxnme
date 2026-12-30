package hxn.me.entities;

import hxn.me.ResMut;

/** The entities that `TransformSystems.propagate` still has to visit. **/
class TransformStack {
	public final entities:Array<Entity> = [];

	public function new() {}
}

/**
	`TransformSystems` sets the `GlobalTransform` of each entity from its
	`Transform` and the `GlobalTransform` of its parent. It runs at the start
	of `Render`, after the app's `Update` systems move the entities. Systems
	that read `GlobalTransform` in `Render` run after it, with
	`after = hxn.me.entities.TransformSystems`.

	It visits each root, then the descendants of each root, so a parent is
	set before its children. Each entity without a `Transform` passes its
	parent's `GlobalTransform` on to its children unchanged. The matrices are
	computed on the CPU, because the hierarchy is a chain of dependent
	steps, and each frame uploads the results to the GPU as they are.
**/
class TransformSystems {
	@:system(Render, description = "Sets the GlobalTransform of each entity from its Transform and its parents")
	static function propagate(roots:Query<Transform, Mut<GlobalTransform>, Without<Parent>>, nested:Query<Transform, Mut<GlobalTransform>, With<Parent>>,
			globals:Query<Mut<GlobalTransform>>, parents:Query<Parent>, children:Query<Children>, stack:ResMut<TransformStack>) {
		var pending = stack.entities;
		var top = 0;
		for (e in roots) {
			var t = e.transform;
			var g = e.globalTransform;
			var qx:Float = t.qx, qy:Float = t.qy, qz:Float = t.qz, qw:Float = t.qw;
			var sx:Float = t.sx, sy:Float = t.sy, sz:Float = t.sz;
			g.xx = (1 - 2 * (qy * qy + qz * qz)) * sx;
			g.xy = 2 * (qx * qy + qz * qw) * sx;
			g.xz = 2 * (qx * qz - qy * qw) * sx;
			g.yx = 2 * (qx * qy - qz * qw) * sy;
			g.yy = (1 - 2 * (qx * qx + qz * qz)) * sy;
			g.yz = 2 * (qy * qz + qx * qw) * sy;
			g.zx = 2 * (qx * qz + qy * qw) * sz;
			g.zy = 2 * (qy * qz - qx * qw) * sz;
			g.zz = (1 - 2 * (qx * qx + qy * qy)) * sz;
			g.tx = t.x;
			g.ty = t.y;
			g.tz = t.z;
			if (children.contains(e.entity))
				for (child in children.get(e.entity).children.list)
					top = push(pending, top, child);
		}
		if (top > 0)
			descend(pending, top, nested, globals, parents, children);
	}

	// Walks the descendants of the roots, a parent before its children.
	static function descend(pending:Array<Entity>, top:Int, nested:Query<Transform, Mut<GlobalTransform>, With<Parent>>,
			globals:Query<Mut<GlobalTransform>>, parents:Query<Parent>, children:Query<Children>) {
		while (top > 0) {
			var entity = pending[--top];
			if (nested.contains(entity)) {
				var parent = parents.get(entity).parent.entity;
				if (globals.contains(parent)) {
					var p = globals.get(parent).globalTransform;
					var pxx:Float = p.xx, pxy:Float = p.xy, pxz:Float = p.xz;
					var pyx:Float = p.yx, pyy:Float = p.yy, pyz:Float = p.yz;
					var pzx:Float = p.zx, pzy:Float = p.zy, pzz:Float = p.zz;
					var ptx:Float = p.tx, pty:Float = p.ty, ptz:Float = p.tz;
					var e = nested.get(entity);
					var t = e.transform;
					var qx:Float = t.qx, qy:Float = t.qy, qz:Float = t.qz, qw:Float = t.qw;
					var sx:Float = t.sx, sy:Float = t.sy, sz:Float = t.sz;
					// The columns of the local matrix, then the parent's matrix applied to each.
					var ax = (1 - 2 * (qy * qy + qz * qz)) * sx, ay = 2 * (qx * qy + qz * qw) * sx, az = 2 * (qx * qz - qy * qw) * sx;
					var bx = 2 * (qx * qy - qz * qw) * sy, by = (1 - 2 * (qx * qx + qz * qz)) * sy, bz = 2 * (qy * qz + qx * qw) * sy;
					var cx = 2 * (qx * qz + qy * qw) * sz, cy = 2 * (qy * qz - qx * qw) * sz, cz = (1 - 2 * (qx * qx + qy * qy)) * sz;
					var x:Float = t.x, y:Float = t.y, z:Float = t.z;
					var g = e.globalTransform;
					g.xx = pxx * ax + pyx * ay + pzx * az;
					g.xy = pxy * ax + pyy * ay + pzy * az;
					g.xz = pxz * ax + pyz * ay + pzz * az;
					g.yx = pxx * bx + pyx * by + pzx * bz;
					g.yy = pxy * bx + pyy * by + pzy * bz;
					g.yz = pxz * bx + pyz * by + pzz * bz;
					g.zx = pxx * cx + pyx * cy + pzx * cz;
					g.zy = pxy * cx + pyy * cy + pzy * cz;
					g.zz = pxz * cx + pyz * cy + pzz * cz;
					g.tx = pxx * x + pyx * y + pzx * z + ptx;
					g.ty = pxy * x + pyy * y + pzy * z + pty;
					g.tz = pxz * x + pyz * y + pzz * z + ptz;
				}
			} else if (globals.contains(entity) && parents.contains(entity)) {
				// Without a Transform, the entity takes its parent's GlobalTransform.
				var parent = parents.get(entity).parent.entity;
				if (globals.contains(parent))
					copy(globals, parent, entity);
			}
			if (children.contains(entity))
				for (child in children.get(entity).children.list)
					top = push(pending, top, child);
		}
	}

	static inline function push(pending:Array<Entity>, top:Int, entity:Entity):Int {
		pending[top] = entity;
		return top + 1;
	}

	static function copy(globals:Query<Mut<GlobalTransform>>, from:Entity, to:Entity):Void {
		var p = globals.get(from).globalTransform;
		var xx = p.xx, xy = p.xy, xz = p.xz, yx = p.yx, yy = p.yy, yz = p.yz;
		var zx = p.zx, zy = p.zy, zz = p.zz, tx = p.tx, ty = p.ty, tz = p.tz;
		var g = globals.get(to).globalTransform;
		g.xx = xx;
		g.xy = xy;
		g.xz = xz;
		g.yx = yx;
		g.yy = yy;
		g.yz = yz;
		g.zx = zx;
		g.zy = zy;
		g.zz = zz;
		g.tx = tx;
		g.ty = ty;
		g.tz = tz;
	}
}
