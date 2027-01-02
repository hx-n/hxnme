package hxn.me.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using haxe.macro.TypedExprTools;

/** What a function does apart from writes. The names are also the arguments of `@:hxnme.effects`. **/
enum Effect {
	/** Waits, for example for a future or a lock. **/
	Blocking;

	/** Reads the clock of the computer. **/
	Clock;

	/** Reads a value that depends on the lengths of the frames. **/
	Frame;

	/** Takes a number from a generator that the app does not seed. **/
	Random;

	/** Uses files, processes or the network. **/
	IO;
}

/**
	What a write changes: the object of the method, what an argument leads to,
	or what a static field holds. `Uses` is an effect instead of a write. Its
	`source` tells what has the effect, for example `calls Sys.sleep`.
**/
enum Target {
	This;
	Arg(index:Int);
	Static(c:ClassType, field:ClassField);
	Uses(effect:Effect, source:String);
	Other;
}

/** One write or effect of a function. `through` is the function that makes it, if it is a function that this one calls. **/
typedef Write = {
	var to:Target;
	var pos:Position;
	var through:Null<String>;
}

/**
	`Writes` finds what a function writes: fields and elements that it assigns,
	properties that it sets, and arrays, maps and bytes that it changes. It
	follows what a local variable holds, closures, and the calls of functions
	that have a body. Haxe types an inline call as the body of the function.
	It finds the effects of the function in the same way. `@:hxnme.effects`
	on a function replaces the effects that its body has, and on a variable
	field gives the effects of reading it.

	The result leaves out what it cannot follow: functions in variables,
	`Dynamic`, interfaces, overrides, and the object that a function returns.
	It also stops at the standard library and at the native libraries of hxn,
	whose code differs between targets.
**/
class Writes {
	// The methods that change the object, of the classes that `follows` leaves out.
	static final CHANGES = [
		"Array" => [
			"push", "pop", "shift", "unshift", "insert", "remove", "reverse", "sort", "splice", "resize"
		],
		"haxe.io.Bytes" => ["set", "blit", "fill", "setDouble", "setFloat", "setUInt16", "setInt32", "setInt64"],
		"haxe.ds.List" => ["add", "push", "pop", "remove", "clear"]
	];
	static final MAP_CHANGES = ["set", "remove", "clear"];

	// The effects of functions whose bodies `follows` leaves out. Each key is a function or, with `*`, each function of a class.
	static final EFFECTS = [
		"hxn.Future.await" => [Blocking],
		"Sys.sleep" => [Blocking],
		"Sys.getChar" => [Blocking],
		"Sys.command" => [Blocking, IO],
		"Sys.time" => [Clock],
		"Sys.cpuTime" => [Clock],
		"Date.now" => [Clock],
		"haxe.Timer.*" => [Clock],
		"Math.random" => [Random],
		"Std.random" => [Random],
		"sys.FileSystem.*" => [IO],
		"sys.io.File.*" => [IO],
		"sys.io.Process.*" => [IO],
		"sys.io.Process.exitCode" => [Blocking, IO],
		"sys.net.Socket.*" => [IO],
		"sys.net.Socket.waitForRead" => [Blocking, IO],
		"sys.net.Host.new" => [Blocking, IO],
		"sys.Http.request" => [Blocking, IO],
		"sys.Http.customRequest" => [Blocking, IO],
		"sys.Http.requestUrl" => [Blocking, IO],
		"sys.thread.Lock.wait" => [Blocking],
		"sys.thread.Semaphore.acquire" => [Blocking],
		"sys.thread.Condition.wait" => [Blocking]
	];
	static inline final DECLARED = ":hxnme.effects";

	// One write for each target of each function, by the name of the function.
	static final known:Map<String, Array<Write>> = [];

	// The functions whose bodies are open, with the writes found so far. Calls to them are recursive.
	static final open:Map<String, {depth:Int, writes:Array<Write>}> = [];
	static var depth = 0;

	// The functions whose writes depend on an open function, which can still grow. `least` is the
	// depth of the outermost open function that the result depends on.
	static final pending:Map<String, {least:Int, writes:Array<Write>}> = [];
	static inline final NONE = 0x7FFFFFFF;
	static var least = NONE;

	/** Returns the writes of the function `field` of `c`, with each place of a write. **/
	public static function of(c:ClassType, field:ClassField):Array<Write>
		return new Writes(c, field).writes;

	/** Returns the name that an error gives the field `field` of `c`. **/
	public static function name(c:ClassType, field:ClassField):String
		return switch c.kind {
			case KAbstractImpl(_.get() => a): a.pack.concat([a.name, field.name]).join(".");
			case _: c.pack.concat([c.name, field.name]).join(".");
		}

	// Returns one write for each target that the function writes. Repeats the body of a
	// recursive function until it finds no new write.
	static function summary(c:ClassType, field:ClassField):Array<Write> {
		if (!follows(c))
			return [for (effect in declared(field)) {to: Uses(effect, 'declares the effect $effect'), pos: field.pos, through: null}];
		var key = c.module + "." + c.name + "." + field.name;
		if (known.exists(key))
			return known.get(key);
		if (pending.exists(key)) {
			var found = pending.get(key);
			least = found.least < least ? found.least : least;
			return found.writes;
		}
		if (open.exists(key)) {
			var found = open.get(key);
			least = found.depth < least ? found.depth : least;
			return found.writes;
		}
		var outer = least;
		var entry = {depth: depth++, writes: []};
		open.set(key, entry);
		while (true) {
			least = NONE;
			var found:Array<Write> = [];
			for (write in of(c, field))
				if (!Lambda.exists(found, w -> same(w.to, write.to)))
					found.push(write);
			var grew = found.length > entry.writes.length;
			entry.writes = found;
			if (least > entry.depth || !grew)
				break;
			if (least == entry.depth)
				pending.clear();
		}
		open.remove(key);
		depth--;
		if (least < entry.depth)
			pending.set(key, {least: least, writes: entry.writes});
		else {
			// Nothing outside depends on this function, so what depends on it is complete too.
			if (least == entry.depth) {
				for (name => found in pending)
					known.set(name, found.writes);
				pending.clear();
			}
			known.set(key, entry.writes);
			least = NONE;
		}
		least = outer < least ? outer : least;
		return entry.writes;
	}

	static function follows(c:ClassType):Bool
		return !c.isExtern && !c.isInterface && switch c.pack {
			case []: !["Array", "String", "Sys", "Std", "Math", "Date"].contains(c.name);
			case ["hxn"]: false;
			case _ if (c.pack[0] == "hxn"): c.pack[1] == "me";
			case _: !["haxe", "sys", "hl", "cpp", "cppia", "eval"].contains(c.pack[0]);
		}

	static function same(a:Target, b:Target):Bool
		return switch [a, b] {
			case [This, This]: true;
			case [Arg(i), Arg(j)]: i == j;
			case [Uses(e, _), Uses(f, _)]: e == f;
			case [Static(c, f), Static(d, g)]: f.name == g.name && c.module == d.module && c.name == d.name;
			case _: false;
		}

	// Returns the effects that `@:hxnme.effects` on `field` lists.
	static function declared(field:ClassField):Array<Effect>
		return [
			for (meta in field.meta.extract(DECLARED))
				for (param in meta.params)
					switch param.expr {
						case EConst(CIdent(name)) if (Type.getEnumConstructs(Effect).contains(name)): Type.createEnum(Effect, name);
						case _: Context.error('@$DECLARED takes ${Type.getEnumConstructs(Effect).join(", ")}', param.pos);
					}
		];

	// Returns the effects of a function that `follows` leaves out.
	static function effects(c:ClassType, field:ClassField):Array<Effect> {
		var path = name(c, field);
		if (EFFECTS.exists(path))
			return EFFECTS.get(path);
		var all = path.substr(0, path.lastIndexOf(".")) + ".*";
		return EFFECTS.exists(all) ? EFFECTS.get(all) : [];
	}

	// Tells whether a call of `c` keeps a function that it takes, and calls it at another time.
	static function defers(c:ClassType):Bool
		return c.pack[0] == "hxn" && c.pack[1] != "me" || c.pack[0] == "sys" && c.pack[1] == "thread";

	final writes:Array<Write> = [];

	// Whether the effects of the body count: not if the function declares its effects, and not in a function for later.
	var counts = true;

	// What each argument and each local leads to, by the id of the variable.
	final leads:Map<Int, Target> = [];

	// The locals that the body assigns again. They can hold another object by then.
	final assigned:Map<Int, Bool> = [];

	function new(c:ClassType, field:ClassField) {
		for (effect in declared(field))
			add(Uses(effect, 'declares the effect $effect'), field.pos, null);
		counts = !field.meta.has(DECLARED);
		switch field.expr() {
			case {expr: TFunction(f)}:
				for (i => arg in f.args)
					leads.set(arg.v.id, Arg(i));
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
				leads.set(v.id, lead(init));
			case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
				// Assigning a local changes what the local holds, and nothing else.
				if (!target.expr.match(TLocal(_)))
					add(lead(target), e.pos, null);
			case TCall(callee, args):
				call(callee, args, e.pos);
				switch callee.expr {
					case TField(_, FInstance(_.get() => c, _, _) | FStatic(_.get() => c, _)) if (defers(c)):
						visit(callee);
						for (arg in args)
							visitLater(arg);
						return;
					case _:
				}
			case TField(_, FInstance(_.get() => c, _, _.get() => field) | FStatic(_.get() => c, _.get() => field)) if (field.kind.match(FVar(_, _))):
				for (effect in declared(field))
					add(Uses(effect, 'reads ${name(c, field)}'), e.pos, null);
			case TNew(_.get() => c, _, args) if (c.constructor != null):
				apply(c, c.constructor.get(), null, args, e.pos);
			case _:
		}
		e.iter(visit);
	}

	// Visits an argument. If it is a function, its effects are not effects of this one.
	function visitLater(e:TypedExpr) {
		var before = counts;
		if (e.expr.match(TFunction(_)))
			counts = false;
		visit(e);
		counts = before;
	}

	function call(callee:TypedExpr, args:Array<TypedExpr>, pos:Position) {
		switch callee.expr {
			case TField(target, FInstance(_.get() => c, _, _.get() => field)):
				if (changes(c, field) || isSetter(field.name, c.fields.get()))
					add(lead(target), pos, null);
				else
					apply(c, field, target, args, pos);
			case TField(_, FStatic(_.get() => c, _.get() => field)):
				if (c.kind.match(KAbstractImpl(_))
					&& (isSetter(field.name, c.statics.get()) || (field.meta.has(":arrayAccess") && args.length > 2)))
					add(lead(args[0]), pos, null);
				else
					apply(c, field, null, args, pos);
			// The element writes of the typed buffers and vectors, for hxcpp and for HashLink.
			case TField(target, FDynamic("__unsafe_set")):
				add(lead(target), pos, null);
			// Haxe puts the body of `haxe.Timer.stamp` here for hxcpp.
			case TField(_, FAnon(_.get() => {name: "__time_stamp"})):
				add(Uses(Clock, "calls haxe.Timer.stamp"), pos, null);
			case TIdent(name) if (StringTools.startsWith(name, "$bset")):
				add(lead(args[0]), pos, null);
			case _:
		}
	}

	// Adds the writes that a call of `field` makes to what this function can reach.
	function apply(c:ClassType, field:ClassField, target:Null<TypedExpr>, args:Array<TypedExpr>, pos:Position) {
		if (!follows(c))
			for (effect in effects(c, field))
				add(Uses(effect, 'calls ${name(c, field)}'), pos, null);
		for (write in summary(c, field)) {
			var through = write.through == null ? name(c, field) : write.through;
			switch write.to {
				case This if (target != null): add(lead(target), pos, through);
				case Arg(i) if (i < args.length): add(lead(args[i]), pos, through);
				case Static(_, _) | Uses(_, _): add(write.to, pos, through);
				case _:
			}
		}
	}

	function add(to:Target, pos:Position, through:Null<String>)
		if (to != Other && (counts || !to.match(Uses(_, _))))
			writes.push({to: to, pos: pos, through: through});

	static function changes(c:ClassType, field:ClassField):Bool {
		var path = c.pack.concat([c.name]).join(".");
		return if (CHANGES.exists(path)) CHANGES.get(path).contains(field.name); else if (path == "haxe.IMap"
			|| (c.pack.join(".") == "haxe.ds" && StringTools.endsWith(c.name, "Map"))) MAP_CHANGES.contains(field.name); else false;
	}

	static function isSetter(name:String, fields:Array<ClassField>):Bool
		return StringTools.startsWith(name, "set_") && Lambda.exists(fields, f -> f.name == name.substr(4) && f.kind.match(FVar(_, AccCall)));

	// Returns what `e` starts from, through any path of fields and elements.
	function lead(e:TypedExpr):Target {
		return switch e.expr {
			case TLocal(v): leads.exists(v.id) ? leads.get(v.id) : Other;
			case TConst(TThis | TSuper): This;
			case TField(_, FStatic(_.get() => c, _.get() => field)) if (field.kind.match(FVar(_, _))): Static(c, field);
			case TField(target, FInstance(_) | FAnon(_) | FDynamic(_)): lead(target);
			case TArray(target, _) | TParenthesis(target) | TMeta(_, target) | TCast(target, _): lead(target);
			case _: Other;
		}
	}
}
#end
