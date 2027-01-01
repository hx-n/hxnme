package hxn.me.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using haxe.macro.TypedExprTools;

/**
	`Effects` makes sure that the body of each system keeps to the access that
	its parameters declare. Systems cannot write through a `Res<T>`, and cannot
	write to a static field, except to a private one of their own class.

	The check covers the writes that the body itself makes: to fields and
	elements, through setters, and with the methods of arrays and maps. Haxe
	types an inline call as the body of the function that it calls, so the
	check covers inline functions too. It does not follow other calls.

	`-D hxnme_effects` also warns about each private static field that a system
	writes, and about the systems that `Scheduler` finds without an order.
**/
class Effects {
	static final ARRAY_WRITES = [
		"push", "pop", "shift", "unshift", "insert", "remove", "reverse", "sort", "splice", "resize"
	];
	static final MAP_WRITES = ["set", "remove", "clear"];

	/** Tells whether the app compiles with `-D hxnme_effects`. **/
	public static function reported():Bool
		return Context.defined("hxnme_effects");

	/** Checks each of `systems` after the compiler typed its body. **/
	public static function check(systems:Array<{id:String, owner:String, name:String}>) {
		var checked = false;
		Context.onAfterTyping(_ -> {
			if (checked)
				return;
			checked = true;
			for (system in systems)
				switch Context.getType(system.owner) {
					case TInst(_.get() => c, _):
						var field = Lambda.find(c.statics.get(), f -> f.name == system.name);
						var body = field == null ? null : field.expr();
						if (body != null)
							new Effects(system.id, c).walk(body);
					case _:
				}
		});
	}

	final id:String;
	final owner:ClassType;

	// The parameters of type `Res<T>`, and the locals that hold what such a parameter leads to, by the id of the variable.
	final reads:Map<Int, {name:String, type:String}> = [];

	// The locals that hold what a static field leads to.
	final statics:Map<Int, StaticField> = [];

	// The locals that the body assigns again. They can hold another object by then.
	final assigned:Map<Int, Bool> = [];
	final done:Map<String, Bool> = [];

	function new(id:String, owner:ClassType) {
		this.id = id;
		this.owner = owner;
	}

	function walk(body:TypedExpr) {
		switch body.expr {
			case TFunction(f):
				for (arg in f.args)
					switch Context.follow(arg.v.t) {
						case TAbstract(_.get() => {pack: ["hxn", "me"], name: "Res"}, [type]):
							reads.set(arg.v.id, {name: arg.v.name, type: haxe.macro.TypeTools.toString(type)});
						case _:
					}
				findAssigned(f.expr);
				visit(f.expr);
			case _:
		}
	}

	function findAssigned(e:TypedExpr) {
		switch e.expr {
			case TBinop(OpAssign | OpAssignOp(_), {expr: TLocal(v)}, _): assigned.set(v.id, true);
			case _:
		}
		e.iter(findAssigned);
	}

	function visit(e:TypedExpr) {
		switch e.expr {
			case TVar(v, init) if (init != null && !assigned.exists(v.id)):
				switch root(init) {
					case Parameter(p): reads.set(v.id, p);
					case Static(field): statics.set(v.id, field);
					case Other:
				}
			case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
				// Assigning a local changes what the local holds, and nothing else.
				if (!target.expr.match(TLocal(_)))
					write(target, e.pos);
			case TCall(callee, args):
				var target = written(callee, args);
				if (target != null)
					write(target, e.pos);
			case _:
		}
		e.iter(visit);
	}

	// Returns the object that a call writes to, or null if the call is not known to write.
	static function written(callee:TypedExpr, args:Array<TypedExpr>):Null<TypedExpr> {
		return switch callee.expr {
			case TField(target, FInstance(_.get() => c, _, _.get() => field)):
				var writes = switch c {
					case {pack: [], name: "Array"}: ARRAY_WRITES.contains(field.name);
					case {pack: ["haxe"], name: "IMap"}: MAP_WRITES.contains(field.name);
					case {pack: ["haxe", "ds"], name: name} if (StringTools.endsWith(name, "Map")): MAP_WRITES.contains(field.name);
					case _: isSetter(field.name, c.fields.get());
				}
				writes ? target : null;
			case TField(_, FStatic(_.get() => c, _.get() => field)) if (args.length > 1 && c.kind.match(KAbstractImpl(_))):
				isSetter(field.name, c.statics.get()) || (field.meta.has(":arrayAccess") && args.length > 2) ? args[0] : null;
			// The element writes of the typed buffers and vectors, for hxcpp and for HashLink.
			case TField(target, FDynamic("__unsafe_set")): target;
			case TIdent(name) if (StringTools.startsWith(name, "$bset")): args[0];
			case _: null;
		}
	}

	static function isSetter(name:String, fields:Array<ClassField>):Bool
		return StringTools.startsWith(name, "set_") && Lambda.exists(fields, f -> f.name == name.substr(4) && f.kind.match(FVar(_, AccCall)));

	// Returns what `e` starts from, through any path of fields and elements.
	function root(e:TypedExpr):Root {
		return switch e.expr {
			case TLocal(v) if (reads.exists(v.id)): Parameter(reads.get(v.id));
			case TLocal(v) if (statics.exists(v.id)): Static(statics.get(v.id));
			case TField(_, FStatic(_.get() => c, _.get() => field)) if (field.kind.match(FVar(_, _))): Static({c: c, field: field});
			case TField(target, FInstance(_) | FAnon(_) | FDynamic(_)): root(target);
			case TArray(target, _) | TParenthesis(target) | TMeta(_, target) | TCast(target, _): root(target);
			case _: Other;
		}
	}

	function write(target:TypedExpr, pos:Position) {
		switch root(target) {
			case Parameter(p):
				report('$id writes through `${p.name}`, which it takes as Res<${p.type}>: take it as ResMut<${p.type}>', pos, true);
			case Static({c: c, field: field}):
				var name = '${c.pack.concat([c.name]).join(".")}.${field.name}';
				if (field.isPublic || c.module != owner.module || c.name != owner.name)
					report('$id writes to the static field $name, which its parameters do not declare: keep the value in a resource, and take it as ResMut<T>', pos,
						true);
				else if (reported())
					report('$id writes to the private static field $name, which its parameters do not declare', pos, false);
			case Other:
		}
	}

	// Reports each message once for each place, because one inline call can make several writes.
	function report(message:String, pos:Position, error:Bool) {
		var key = message + Std.string(pos);
		if (done.exists(key))
			return;
		done.set(key, true);
		if (error)
			Context.reportError(message, pos);
		else
			Context.warning(message, pos);
	}
}

private typedef StaticField = {c:ClassType, field:ClassField};

private enum Root {
	Parameter(p:{name:String, type:String});
	Static(field:StaticField);
	Other;
}
#end
