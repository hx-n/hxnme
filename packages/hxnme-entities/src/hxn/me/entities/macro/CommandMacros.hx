package hxn.me.entities.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import hxn.me.entities.macro.Storage;

/**
	`CommandMacros` expands the macro methods of `hxn.me.entities.Commands`.
	Each component value, such as `Position({x: 1, y: 2})`, becomes a row of the
	staging column of `Position`, so a command allocates no object for it.
**/
class CommandMacros {
	// The components that only setParent and removeParent change.
	static final MANAGED = ["hxn.me.entities.Parent", "hxn.me.entities.Children"];

	/** Expands `commands.spawn(components...)`. **/
	public static function spawn(self:Expr, components:Array<Expr>):Expr {
		var pos = Context.currentPos();
		var parts:Array<Expr> = [];
		var seen = [];
		var values = [];
		for (expr in components) {
			var value = parse(expr);
			if (seen.contains(value.component.path))
				Context.error('the entity gets ${value.component.path} more than once', expr.pos);
			seen.push(value.component.path);
			values.push(value);
		}
		// Each component that a component requires comes with its defaults, unless the entity gets it.
		var i = 0;
		while (i < values.length) {
			for (t in values[i].component.requires) {
				var c = required(t, values[i]);
				if (!seen.contains(c.path)) {
					seen.push(c.path);
					values.push({component: c, value: null, pos: values[i].pos});
				}
			}
			i++;
		}
		for (value in values) {
			var row = stage(value);
			var id = Storage.id(value.component);
			parts.push(macro __hxnme_commands.part($id, $row));
		}
		var count = parts.length;
		return macro @:pos(pos) {
			var __hxnme_commands:hxn.me.entities.Commands = $self;
			var __hxnme_entity = __hxnme_commands.beginSpawn($v{count});
			$b{parts};
			__hxnme_entity;
		};
	}

	/** Expands `commands.add(entity, component)`. **/
	public static function add(self:Expr, entity:Expr, component:Expr):Expr {
		var value = parse(component);
		var row = stage(value);
		var id = Storage.id(value.component);
		var missing = [];
		var seen = [value.component.path];
		var queue = [value];
		while (queue.length > 0) {
			var v = queue.shift();
			for (t in v.component.requires) {
				var c = required(t, v);
				if (seen.contains(c.path))
					continue;
				seen.push(c.path);
				var other = {component: c, value: null, pos: v.pos};
				queue.push(other);
				var otherId = Storage.id(c);
				var otherRow = stage(other);
				missing.push(macro __hxnme_commands.addMissing(__hxnme_entity, $otherId, $otherRow));
			}
		}
		return macro @:pos(Context.currentPos()) {
			var __hxnme_commands:hxn.me.entities.Commands = $self;
			var __hxnme_entity:hxn.me.entities.Entity = $entity;
			__hxnme_commands.addStaged(__hxnme_entity, $id, $row);
			$b{missing};
		};
	}

	/** Expands `commands.remove(entity, Type)`. **/
	public static function remove(self:Expr, entity:Expr, component:Expr):Expr {
		var c = Storage.component(typeOf(component), component.pos);
		managed(c, component.pos);
		var id = Storage.id(c);
		return macro @:pos(Context.currentPos()) ($self : hxn.me.entities.Commands).removeId($entity, $id);
	}

	// Returns the component `t` that `value` requires. It must need no value.
	static function required(t:haxe.macro.Type, value:{component:Component, value:Null<Expr>, pos:Position}):Component {
		var c = Storage.component(t, value.component.pos);
		if (Lambda.exists(c.fields, f -> f.fallback == null))
			Context.error('${value.component.path} requires ${c.path}, whose fields must all be optional', value.component.pos);
		return c;
	}

	static function managed(c:Component, pos:Position) {
		if (MANAGED.contains(c.path))
			Context.error('${c.path} changes only through commands.setParent and commands.removeParent', pos);
	}

	// Reads `Type(value)`, `Type()` or `Type`.
	static function parse(expr:Expr):{component:Component, value:Null<Expr>, pos:Position} {
		var typeExpr = expr;
		var value = null;
		switch expr.expr {
			case ECall(callee, args):
				typeExpr = callee;
				if (args.length > 1)
					Context.error("a component takes one value, such as Position({x: 0, y: 0})", expr.pos);
				value = args.length == 1 ? args[0] : null;
			case _:
		}
		var c = Storage.component(typeOf(typeExpr), typeExpr.pos);
		managed(c, expr.pos);
		var required = c.fields.filter(f -> f.fallback == null);
		if (value == null && required.length > 0)
			Context.error('${c.path} has fields, so it takes a value, such as ${c.name}({${required.map(f -> f.name + ": ...").join(", ")}})', expr.pos);
		if (value != null && c.fields.length == 0)
			Context.error('${c.path} has no fields, so it takes no value: write ${c.name}', expr.pos);
		return {component: c, value: value, pos: expr.pos};
	}

	// Returns the expression that adds the value to the staging column of its component, and gives the row.
	// An object literal gives each field directly, so no object is made. Any other value is read
	// field by field. A field that the value leaves out gets its fallback.
	static function stage(value:{component:Component, value:Null<Expr>, pos:Position}):Expr {
		var c = value.component;
		var column:ComplexType = TPath(c.column);
		var id = Storage.id(c);
		var push = macro(cast __hxnme_commands.stage($id) : $column).push;
		var given = value.value;
		switch given == null ? null : given.expr {
			case null:
				var fallbacks = [for (f in c.fields) f.fallback];
				return macro $push($a{fallbacks});
			case EObjectDecl(decl):
				for (d in decl)
					if (!Lambda.exists(c.fields, f -> f.name == d.field))
						Context.error('${c.path} has no field ${d.field}', given.pos);
				var args = [];
				for (f in c.fields) {
					var t = f.type;
					var d = Lambda.find(decl, d -> d.field == f.name);
					if (d != null)
						args.push(macro @:pos(d.expr.pos) ($e{d.expr} : $t));
					else if (f.fallback != null)
						args.push(f.fallback);
					else
						Context.error('the value of ${c.path} lacks the field ${f.name}', given.pos);
				}
				return macro @:pos(value.pos) $push($a{args});
			case _:
				var componentType = c.type;
				var args = [];
				for (f in c.fields) {
					var n = f.name;
					args.push(f.fallback == null ? macro __hxnme_value.$n : macro {
						var field = __hxnme_value.$n;
						field == null ? ${f.fallback} : field;
					});
				}
				return macro @:pos(value.pos) {
					var __hxnme_value:$componentType = $given;
					$push($a{args});
				};
		}
	}

	// Returns the type that a type name such as `Position` or `game.Position` refers to where the macro is called.
	static function typeOf(expr:Expr):haxe.macro.Type
		return Context.resolveType(Storage.typePath(expr), expr.pos);
}
#end
