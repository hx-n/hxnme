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
	/** Expands `commands.spawn(components...)`. **/
	public static function spawn(self:Expr, components:Array<Expr>):Expr {
		var pos = Context.currentPos();
		var parts:Array<Expr> = [];
		var seen = [];
		for (expr in components) {
			var value = parse(expr);
			if (seen.contains(value.component.path))
				Context.error('the entity gets ${value.component.path} more than once', expr.pos);
			seen.push(value.component.path);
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
		return macro @:pos(Context.currentPos()) {
			var __hxnme_commands:hxn.me.entities.Commands = $self;
			var __hxnme_entity:hxn.me.entities.Entity = $entity;
			__hxnme_commands.addStaged(__hxnme_entity, $id, $row);
		};
	}

	/** Expands `commands.remove(entity, Type)`. **/
	public static function remove(self:Expr, entity:Expr, component:Expr):Expr {
		var c = Storage.component(typeOf(component), component.pos);
		var id = Storage.id(c);
		return macro @:pos(Context.currentPos()) ($self : hxn.me.entities.Commands).removeId($entity, $id);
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
		if (value == null && c.fields.length > 0)
			Context.error('${c.path} has fields, so it takes a value, such as ${c.name}({${c.fields.map(f -> f.name + ": ...").join(", ")}})', expr.pos);
		if (value != null && c.fields.length == 0)
			Context.error('${c.path} has no fields, so it takes no value: write ${c.name}', expr.pos);
		return {component: c, value: value, pos: expr.pos};
	}

	// Returns the expression that adds the value to the staging column of its component, and gives the row.
	static function stage(value:{component:Component, value:Null<Expr>, pos:Position}):Expr {
		var c = value.component;
		var column:ComplexType = TPath(c.column);
		var id = Storage.id(c);
		var componentType = c.type;
		var args = [for (n in [for (f in c.fields) f.name]) macro __hxnme_value.$n];
		if (value.value == null)
			return macro(cast __hxnme_commands.stage($id) : $column).push();
		var given = value.value;
		return macro @:pos(value.pos) {
			var __hxnme_value:$componentType = $given;
			(cast __hxnme_commands.stage($id) : $column).push($a{args});
		};
	}

	// Returns the type that a type name such as `Position` or `game.Position` refers to where the macro is called.
	static function typeOf(expr:Expr):haxe.macro.Type {
		var parts = [];
		function walk(e:Expr)
			switch e.expr {
				case EConst(CIdent(name)):
					parts.unshift(name);
				case EField(owner, name):
					parts.unshift(name);
					walk(owner);
				case _:
					Context.error("write a component type here, such as Position", e.pos);
			}
		walk(expr);
		var name = parts.pop();
		return Context.resolveType(TPath({pack: parts, name: name}), expr.pos);
	}
}
#end
