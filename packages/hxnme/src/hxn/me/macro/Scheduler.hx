package hxn.me.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

private typedef Param = {
	var write:Bool;
	var type:Type;
	var key:String;
	var parameter:Null<Parameter>;
}

// What a system parameter type declares with its metadata.
private typedef Parameter = {
	var reads:Array<String>;
	var writes:Array<String>;
	var needs:Array<Type>;
	var after:Null<String>;
	var edge:Null<{relation:String, target:String, id:String}>;

	// The type whose resources an `AllMut<T>` holds, or null for any other type.
	var all:Null<Type>;
}

private typedef Ref = {
	var text:String;
	var pos:Position;
}

private typedef System = {
	var id:String;
	var owner:String;
	var name:String;
	var phase:String;
	var description:Null<String>;
	var after:Array<Ref>;
	var before:Array<Ref>;
	var params:Array<Param>;
	var pos:Position;
	var index:Int;
}

/**
	`Scheduler` generates `hxn.me.Schedule` from the systems of an app.
	Systems are static functions with `@:system`. The systems come from the
	classes that the app passes, from each plugin class, and from the classes
	that a plugin class lists with `@:systems`. Each phase gets one method that calls its
	systems directly, in an order that obeys every `before` and `after`.
	Where no constraint applies, the systems of the plugins come first, in
	plugin order. The systems of the app follow, in the order that the app
	passes their classes. The systems of one class keep their declaration order.
	The phase `Quit` runs its systems in the reverse of that order.
**/
class Scheduler {
	// Lists the phases of hxn.me.Phase: those of a frame in the order that they run, then those between frames.
	static final PHASES = ["Start", "Begin", "Fixed", "Update", "Render", "Suspend", "Resume", "Quit"];

	// Lists the resources that every schedule has, and the public fields that hold them.
	static final KERNEL = [
		{key: "hxn.me.Time", field: "time"},
		{key: "hxn.me.Lifecycle", field: "lifecycle"},
		{key: "hxn.me.Display", field: "display"}
	];

	// The metadata of a system parameter type. The schedule creates one instance of the
	// class, from the resources that its constructor takes. The class lists what it reads
	// and writes, and the method with AFTER_SYSTEM runs after each system that takes it.
	static inline final PARAMETER = ":hxnme.parameter";
	static inline final READS = ":hxnme.reads";
	static inline final WRITES = ":hxnme.writes";
	static inline final AFTER_SYSTEM = ":hxnme.afterSystem";

	// The system parameter type that holds every resource of a kind.
	static inline final ALL = "AllMut";

	// The kernel's system that closes the assets, for an app that loads some.
	static inline final ASSETS = "hxn.me.Assets";
	static inline final ASSET_SYSTEMS = "hxn.me.AssetSystems";

	static var generated = false;

	// The plugin that adds the systems of each class of systems.
	static var pluginOf:Map<String, String> = [];

	/** Returns the expression that `hxn.me.App.run(classes)` becomes. **/
	public static function run(classes:Array<Expr>):Expr {
		var schedule = schedule(classes);
		var host = Registry.provider("hxn.me.Host");
		if (host == null)
			host = macro new hxn.me.HeadlessHost();
		return macro {
			hxn.me.Plugins.start();
			var schedule = $schedule;
			$host.run(new hxn.me.AppLoop(schedule, schedule.time, schedule.lifecycle, schedule.display));
		};
	}

	/** Returns the expression that `hxn.me.App.schedule(classes)` becomes. **/
	public static function schedule(classes:Array<Expr>):Expr {
		if (generated)
			Context.error("the app calls hxn.me.App.run or hxn.me.App.schedule once", Context.currentPos());
		generated = true;
		var owners:Array<String> = [];
		function own(path:String)
			if (!owners.contains(path))
				owners.push(path);
		pluginOf = [];
		for (manifest in Registry.plugins()) {
			var plugin = manifest.plugin;
			Context.getType(plugin);
			own(plugin);
			pluginOf.set(plugin, manifest.name);
			for (path in Registry.systemClasses(plugin)) {
				own(path);
				if (!pluginOf.exists(path))
					pluginOf.set(path, manifest.name);
			}
		}
		var systems = [];
		for (owner in owners)
			collect(owner, systems);
		var plugins = owners.length;
		for (expr in classes)
			own(classOf(expr, "hxn.me.App.schedule takes the classes that hold the app's systems"));
		var ofApp = [];
		for (owner in owners.slice(plugins))
			collect(owner, ofApp);
		// The kernel's system comes between those of the plugins and those of the app, so
		// that in `Quit` the assets close after the app and before what the plugins hold.
		if (Lambda.exists(systems.concat(ofApp), takesAssets))
			collect(ASSET_SYSTEMS, systems);
		systems = systems.concat(ofApp);
		for (i => system in systems)
			system.index = i;
		findAll(systems);
		define(systems);
		Effects.check([for (s in systems) {id: s.id, owner: s.owner, name: s.name, phase: s.phase}]);
		return macro new hxn.me.Schedule();
	}

	// Gives each `AllMut<T>` the resources of the other parameters that are a `T`, or an abstract over `T`.
	static function findAll(systems:Array<System>) {
		var params = [for (s in systems) for (p in s.params) p];
		var resources = new Map<String, Type>();
		var keys = [];
		function add(key:String, type:Type)
			if (!resources.exists(key)) {
				resources.set(key, type);
				keys.push(key);
			}
		for (p in params)
			if (p.parameter == null)
				add(p.key, p.type);
			else
				for (need in p.parameter.needs)
					add(TypeTools.toString(need), need);
		for (p in params)
			if (p.parameter != null && p.parameter.all != null) {
				var kind = TypeTools.toString(Context.follow(p.parameter.all));
				for (key in keys)
					if (TypeTools.toString(underlying(resources.get(key))) == kind) {
						p.parameter.needs.push(resources.get(key));
						p.parameter.reads.push(key);
						p.parameter.writes.push(key);
					}
			}
	}

	// Returns the type that holds the values of `type` at run time, past typedefs and one abstract.
	static function underlying(type:Type):Type {
		return switch Context.follow(type) {
			case TAbstract(_.get() => a, params) if (!a.meta.has(":coreType")):
				Context.follow(TypeTools.applyTypeParameters(a.type, a.params, params));
			case other: other;
		}
	}

	static function takesAssets(system:System):Bool
		return Lambda.exists(system.params,
			p -> p.key == ASSETS || (p.parameter != null && Lambda.exists(p.parameter.needs, need -> TypeTools.toString(need) == ASSETS)));

	/** Returns the path of the class that `expr` refers to. It types `expr` where `expr` appears. **/
	public static function classOf(expr:Expr, message:String):String {
		return switch Context.typeExpr(expr).expr {
			case TTypeExpr(TClassDecl(c)): path(c.get());
			case _: Context.error(message, expr.pos);
		}
	}

	static function path(c:{module:String, name:String}):String
		return typePath(c);

	/**
		Returns the path that refers to the type `t` in code. Its module is
		followed by its name when `t` is not the main type of its module, as for
		`spin.SpinPlugin.Spin`.
	**/
	static function typePath(t:{module:String, name:String}):String
		return t.module.split(".").pop() == t.name ? t.module : '${t.module}.${t.name}';

	// `@:access` matches a class by its package and name, not by its module.
	static function accessPath(owner:String):Array<String> {
		return switch Context.getType(owner) {
			case TInst(c, _): c.get().pack.concat([c.get().name]);
			case _: owner.split(".");
		}
	}

	// Adds the systems of the class `owner`, in declaration order.
	static function collect(owner:String, systems:Array<System>) {
		var c = switch Context.getType(owner) {
			case TInst(c, _): c.get();
			case _: Context.error('$owner is not a class', Context.currentPos());
		}
		for (field in c.fields.get())
			if (field.meta.has(":system"))
				Context.error('$owner.${field.name} is not static: a system is a static function', field.meta.extract(":system")[0].pos);
		for (field in c.statics.get()) {
			var meta = field.meta.extract(":system");
			if (meta.length == 0)
				continue;
			var id = '$owner.${field.name}';
			var at = meta[0].pos;
			if (meta.length > 1)
				Context.error('$id has more than one @:system', at);
			var args = switch [field.kind, Context.follow(field.type)] {
				case [FMethod(_), TFun(args, ret)]:
					if (!isVoid(ret))
						Context.error('$id returns a value: a system returns Void', at);
					args;
				case _: Context.error('$id is not a function: @:system marks a static function', at);
			}
			var system:System = {
				id: id,
				owner: owner,
				name: field.name,
				phase: null,
				description: null,
				after: [],
				before: [],
				params: [],
				pos: at,
				index: systems.length,
			};
			read(meta[0], system);
			for (arg in args) {
				var param = parameter(arg.t, at);
				if (param == null)
					Context.error('$id takes `${arg.name}:${TypeTools.toString(arg.t)}`: a system takes Res<T>, ResMut<T> or a system parameter type', at);
				for (other in system.params)
					if (other.key == param.key)
						Context.error('$id takes ${param.key} twice', at);
				system.params.push(param);
			}
			systems.push(system);
		}
	}

	// Reads the phase, the constraints and the description from
	// `@:system(Phase, after = ..., before = ..., description = "...")`.
	static function read(meta:MetadataEntry, system:System) {
		if (meta.params.length == 0)
			Context.error('${system.id} has no phase: write @:system(${PHASES.join(" | ")})', meta.pos);
		var phase = dotted(meta.params[0]).split(".").pop();
		if (!PHASES.contains(phase))
			Context.error('`$phase` is not a phase: use ${PHASES.slice(0, -1).join(", ")} or ${PHASES[PHASES.length - 1]}', meta.params[0].pos);
		system.phase = phase;
		for (param in meta.params.slice(1)) {
			switch param.expr {
				case EBinop(OpAssign, {expr: EConst(CIdent(key))}, value) if (key == "after" || key == "before"):
					var values = switch value.expr {
						case EArrayDecl(values): values;
						case _: [value];
					}
					var refs = key == "after" ? system.after : system.before;
					for (value in values)
						refs.push({text: dotted(value), pos: value.pos});
				case EBinop(OpAssign, {expr: EConst(CIdent("description"))}, value):
					system.description = text(value, "description");
				case _:
					Context.error('@:system takes a phase, then `after = ...`, `before = ...` and `description = "..."`', param.pos);
			}
		}
	}

	/** Returns the string that `expr` holds. `key` identifies it in the error. **/
	public static function text(expr:Expr, key:String):String {
		return switch expr.expr {
			case EConst(CString(value)): value;
			case _: Context.error('`$key` takes a string', expr.pos);
		}
	}

	// Returns a dotted name: `move`, `Movement`, `game.Movement.move`.
	static function dotted(expr:Expr):String {
		return switch expr.expr {
			case EConst(CIdent(name)): name;
			case EField(owner, name): dotted(owner) + "." + name;
			case _: Context.error("name a system or a class of systems here", expr.pos);
		}
	}

	static function isVoid(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {pack: [], name: "Void"}, _): true;
			case _: false;
		}
	}

	// Returns the parameter that `type` declares, or null if a system cannot take `type`.
	static function parameter(type:Type, at:Position):Null<Param> {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {pack: ["hxn", "me"], name: name}, [resource]) if (name == "Res" || name == "ResMut"):
				checkResource(resource, at);
				{write: name == "ResMut", type: resource, key: TypeTools.toString(resource), parameter: null};
			case TInst(_.get() => {pack: ["hxn", "me"], name: ALL}, [all]):
				var followed = Context.follow(type);
				{
					write: false,
					type: followed,
					key: TypeTools.toString(followed),
					parameter: {
						reads: [],
						writes: [],
						needs: [],
						after: null,
						edge: null,
						all: all
					}
				};
			case TInst(_.get() => c, _) if (c.meta.has(PARAMETER)):
				var followed = Context.follow(type);
				var key = TypeTools.toString(followed);
				var constructor = c.constructor == null ? null : c.constructor.get();
				var needs = switch constructor == null || !constructor.isPublic ? null : Context.follow(constructor.type) {
					case TFun(args, _): [for (arg in args) arg.t];
					case _: Context.error('`$key` is a system parameter type without a public constructor', at);
				}
				for (need in needs)
					checkResource(need, at);
				var after = null;
				for (field in c.fields.get())
					if (field.meta.has(AFTER_SYSTEM))
						after = field.name;
				var edge = null;
				for (entry in c.meta.extract(Graph.EDGE)) {
					var values = [for (param in entry.params) text(param, "@:hxnme.graphEdge")];
					if (values.length != 3)
						Context.error("@:hxnme.graphEdge takes a relation, a schema and the id of a node", entry.pos);
					edge = {relation: values[0], target: values[1], id: values[2]};
				}
				{
					write: false,
					type: followed,
					key: key,
					parameter: {
						reads: strings(c.meta.extract(READS)),
						writes: strings(c.meta.extract(WRITES)),
						needs: needs,
						after: after,
						edge: edge,
						all: null
					}
				};
			case _: null;
		}
	}

	// Fails unless `resource` is a class whose constructor takes no arguments, or an abstract with a static `create()`.
	static function checkResource(resource:Type, at:Position) {
		switch Context.follow(resource) {
			case TInst(_.get() => c, _) if (!c.isInterface && c.kind.match(KNormal) && constructible(c)):
			case TAbstract(_.get() => a, _) if (a.impl != null && TypeTools.findField(a.impl.get(), "create", true) != null):
			case _:
				Context.error('`${TypeTools.toString(resource)}` cannot be a resource: a resource is a class whose constructor takes no arguments, or an abstract with a static `create()`', at);
		}
	}

	// Returns the strings of each entry of a metadata, such as `@:hxnme.reads("a", "b")`.
	static function strings(entries:Array<MetadataEntry>):Array<String> {
		var out = [];
		for (entry in entries)
			for (param in entry.params)
				out.push(text(param, entry.name));
		return out;
	}

	static function constructible(c:ClassType):Bool {
		if (c.constructor == null)
			return false;
		return switch Context.follow(c.constructor.get().type) {
			case TFun(args, _): Lambda.foreach(args, arg -> arg.opt);
			case _: false;
		}
	}

	// Returns the systems that `ref` refers to in the phase of `system`. `ref` is a
	// constraint of `system`.
	static function resolve(ref:Ref, system:System, systems:Array<System>):Array<System> {
		var text = ref.text;
		if (text.indexOf(".") < 0)
			for (other in systems)
				if (other.owner == system.owner && other.name == text)
					return checkPhase(other, ref, system);
		function names(full:String)
			return full == text || StringTools.endsWith(full, "." + text);
		var named = systems.filter(other -> names(other.id));
		var owners = [];
		for (other in systems)
			if (names(other.owner) && !owners.contains(other.owner))
				owners.push(other.owner);
		var count = named.length + owners.length;
		if (count == 0)
			Context.error('${system.id} refers to `$text`, which is no system of the app and no class of its systems', ref.pos);
		if (count > 1) {
			var all = named.map(s -> s.id).concat(owners);
			Context.error('${system.id} refers to `$text`, which could be ${all.join(" or ")}: write the full path', ref.pos);
		}
		if (named.length == 1)
			return checkPhase(named[0], ref, system);
		return systems.filter(other -> other.owner == owners[0] && other.phase == system.phase && other != system);
	}

	static function checkPhase(other:System, ref:Ref, system:System):Array<System> {
		if (other == system)
			Context.error('${system.id} refers to itself in a constraint', ref.pos);
		if (other.phase != system.phase)
			Context.error('${system.id} runs in ${system.phase}, and `${ref.text}` refers to ${other.id}, which runs in ${other.phase}', ref.pos);
		return [other];
	}

	// Returns the systems of one phase in run order. Each system comes after
	// the systems it must follow. Where the constraints permit more than one
	// order, the default order applies.
	static function order(phase:String, all:Array<System>):Array<System> {
		var systems = all.filter(s -> s.phase == phase);
		var before = new Map<Int, Array<Int>>();
		var waiting = new Map<Int, Int>();
		for (s in systems) {
			before.set(s.index, []);
			waiting.set(s.index, 0);
		}
		function edge(first:System, then:System) {
			var next = before.get(first.index);
			if (next.contains(then.index))
				return;
			next.push(then.index);
			waiting.set(then.index, waiting.get(then.index) + 1);
		}
		for (s in systems) {
			for (ref in s.after)
				for (other in resolve(ref, s, all))
					edge(other, s);
			for (ref in s.before)
				for (other in resolve(ref, s, all))
					edge(s, other);
		}
		var out = [];
		var left = systems.copy();
		// Plugins quit before the plugins that they require, and the app before all of them.
		if (phase == "Quit")
			left.reverse();
		while (left.length > 0) {
			var ready = Lambda.find(left, s -> waiting.get(s.index) == 0);
			if (ready == null)
				Context.error('the $phase systems are ordered in a cycle, each running before the next: ${cycle(left, before, all)}', left[0].pos);
			left.remove(ready);
			out.push(ready);
			for (index in before.get(ready.index))
				waiting.set(index, waiting.get(index) - 1);
		}
		return out;
	}

	// Returns a cycle in `left`. Each system in `left` waits on another one in `left`.
	static function cycle(left:Array<System>, before:Map<Int, Array<Int>>, all:Array<System>):String {
		var inLeft = [for (s in left) s.index];
		var path = [left[0].index];
		while (true) {
			var next = Lambda.find(before.get(path[path.length - 1]), i -> inLeft.contains(i));
			var seen = path.indexOf(next);
			if (seen >= 0)
				return path.slice(seen).concat([next]).map(i -> all[i].id).join(" -> ");
			path.push(next);
		}
	}

	// Returns the systems that each system must follow, by the index of the system.
	static function constraints(systems:Array<System>):Map<Int, Array<System>> {
		var after = new Map<Int, Array<System>>();
		for (s in systems)
			after.set(s.index, []);
		for (s in systems) {
			for (ref in s.after)
				for (other in resolve(ref, s, systems))
					after.get(s.index).push(other);
			for (ref in s.before)
				for (other in resolve(ref, s, systems))
					after.get(other.index).push(s);
		}
		return after;
	}

	// Returns the names of what `system` reads and writes. `deferred` holds the writes that
	// only its parameters make, after the system returns.
	static function accessOf(system:System):{reads:Array<String>, writes:Array<String>, deferred:Array<String>} {
		var reads = [], writes = [], direct = [], deferred = [];
		function note(names:Array<String>, name:String)
			if (!names.contains(name))
				names.push(name);
		for (p in system.params)
			if (p.parameter == null) {
				note(p.write ? writes : reads, p.key);
				if (p.write)
					note(direct, p.key);
			} else {
				for (name in p.parameter.reads)
					note(reads, name);
				for (name in p.parameter.writes) {
					note(writes, name);
					note(p.parameter.after == null ? direct : deferred, name);
				}
			}
		return {reads: reads, writes: writes, deferred: deferred.filter(name -> !direct.contains(name))};
	}

	// Warns about each two systems of a phase where one writes what the other reads or writes,
	// and no constraint orders them. `systems` is in run order. The systems of one class keep
	// their declaration order, so they need no constraint.
	static function warnUnordered(systems:Array<System>, after:Map<Int, Array<System>>) {
		var access = [for (s in systems) s.index => accessOf(s)];
		// The systems that come before each system through any number of constraints.
		var earlier = new Map<Int, Array<Int>>();
		for (then in systems) {
			var known = [];
			for (other in after.get(then.index))
				for (index in [other.index].concat(earlier.get(other.index)))
					if (!known.contains(index))
						known.push(index);
			earlier.set(then.index, known);
		}
		for (i => first in systems)
			for (then in systems.slice(i + 1)) {
				if (first.owner == then.owner || earlier.get(then.index).contains(first.index))
					continue;
				var a = access.get(first.index), b = access.get(then.index);
				var shared = a.writes.filter(name -> (b.reads.contains(name) || b.writes.contains(name))
					&& !(a.deferred.contains(name) && b.deferred.contains(name)));
				for (name in a.reads)
					if (b.writes.contains(name) && !shared.contains(name))
						shared.push(name);
				if (shared.length > 0)
					Context.warning('${then.id} and ${first.id} both use ${shared.join(", ")}, and no constraint orders them: ${first.id} runs first', then.pos);
			}
	}

	static function define(systems:Array<System>) {
		var pos = Context.currentPos();
		var resources:Array<Param> = [];
		var parameters:Array<Param> = [];
		var users = new Map<String, {reads:Array<String>, writes:Array<String>}>();
		function addResource(p:Param) {
			if (users.exists(p.key))
				return;
			resources.push(p);
			users.set(p.key, {reads: [], writes: []});
		}
		for (kernel in KERNEL)
			addResource({write: false, type: Context.getType(kernel.key), key: kernel.key, parameter: null});
		for (s in systems)
			for (p in s.params) {
				if (p.parameter == null) {
					addResource(p);
					(p.write ? users.get(p.key).writes : users.get(p.key).reads).push(s.id);
					continue;
				}
				for (need in p.parameter.needs)
					addResource({write: false, type: need, key: TypeTools.toString(need), parameter: null});
				if (!users.exists(p.key)) {
					parameters.push(p);
					users.set(p.key, {reads: [], writes: []});
				}
				users.get(p.key).reads.push(s.id);
			}
		var fields:Array<Field> = [];
		var creates:Array<Expr> = [];
		var clears:Array<Expr> = [];
		var finds:Array<Expr> = [];
		var names = new Map<String, String>();
		for (i in 0...resources.length) {
			var r = resources[i];
			var type = Context.toComplexType(r.type);
			var use = users.get(r.key);
			var kernel = Lambda.find(KERNEL, k -> k.key == r.key);
			var name = kernel == null ? 'resource$i' : kernel.field;
			names.set(r.key, name);
			fields.push({
				name: name,
				doc: '`${r.key}`. Read by: ${list(use.reads)}. Written by: ${list(use.writes)}.',
				access: [kernel == null ? APrivate : APublic, AFinal],
				kind: FVar(type, null),
				pos: pos,
			});
			var create = switch [Context.follow(r.type), type] {
				case [TAbstract(_.get() => a, _), _]:
					// Abstracts make their instance with `create()`, which can read
					// the type parameters from the expected type.
					var path = typePath(a).split(".");
					macro($p{path}.create() : $type);
				case [_, TPath(p)]: {expr: ENew(p, []), pos: pos};
				case _: throw "unreachable";
			}
			creates.push(macro $i{name} = $create);
			switch Context.follow(r.type) {
				case TInst(_.get() => c, []) if (!c.isPrivate):
					finds.push(macro if (type == cast $p{typePath(c).split(".")}) return $i{name});
				case _:
			}
			if (isEvents(r.type))
				clears.push(macro $i{name}.clear());
		}
		// Parameters come after the resources that their constructors take.
		for (i in 0...parameters.length) {
			var p = parameters[i];
			var type = Context.toComplexType(p.type);
			var name = 'parameter$i';
			names.set(p.key, name);
			fields.push({
				name: name,
				doc: '`${p.key}`. Taken by: ${list(users.get(p.key).reads)}.',
				access: [APrivate, AFinal],
				kind: FVar(type, null),
				pos: pos,
			});
			var path = switch type {
				case TPath(path): path;
				case _: throw "unreachable";
			}
			var args = [for (need in p.parameter.needs) macro $i{names.get(TypeTools.toString(need))}];
			if (p.parameter.all != null) {
				var item = Context.toComplexType(p.parameter.all);
				args = [macro $a{args.map(arg -> macro(cast $arg : $item))}];
			}
			creates.push(macro $i{name} = ${{expr: ENew(path, args), pos: pos}});
		}
		fields.push({
			name: "new",
			doc: "Creates the resources of the app's systems.",
			access: [APublic],
			kind: FFun({args: [], ret: null, expr: macro $b{creates}}),
			pos: pos,
		});
		fields.push({
			name: "resource",
			doc: "Returns the resource of the class `type`, or null if no system takes one.",
			access: [APublic],
			kind: FFun({args: [{name: "type", type: macro :Class<Dynamic>}], ret: macro :Dynamic, expr: macro $b{finds.concat([macro return null])}}),
			pos: pos,
		});
		var ordered = new Map<String, Array<System>>();
		var after = constraints(systems);
		for (phase in PHASES) {
			var calls:Array<Expr> = [];
			var lines = [];
			ordered.set(phase, order(phase, systems));
			if (Effects.reported())
				warnUnordered(ordered.get(phase), after);
			for (s in ordered.get(phase)) {
				var args = [for (p in s.params) macro $i{names.get(p.key)}];
				calls.push(macro $p{s.owner.split(".").concat([s.name])}($a{args}));
				for (p in s.params)
					if (p.parameter != null && p.parameter.after != null) {
						var method = p.parameter.after;
						calls.push(macro $i{names.get(p.key)}.$method());
					}
				var access = accessOf(s);
				var described = s.description == null ? "" : '. ${s.description}';
				lines.push('\t${s.id}: reads ${list(access.reads)}, writes ${list(access.writes)}$described');
			}
			fields.push({
				name: phase.charAt(0).toLowerCase() + phase.substr(1),
				doc: lines.length == 0 ? 'Runs the $phase phase, which has no systems.' : 'Runs the $phase phase:\n' + lines.join("\n"),
				access: [APublic],
				kind: FFun({args: [], ret: macro :Void, expr: macro $b{calls}}),
				pos: pos,
			});
		}
		fields.push({
			name: "end",
			doc: "Ends the frame: clears each event queue, after `Render`.",
			access: [APublic],
			kind: FFun({args: [], ret: macro :Void, expr: macro $b{clears}}),
			pos: pos,
		});
		var owners = [];
		for (s in systems)
			if (!owners.contains(s.owner))
				owners.push(s.owner);
		var definition:TypeDefinition = {
			pack: ["hxn", "me"],
			name: "Schedule",
			doc: "The systems of the app in frame order, generated by hxnme at compile time.",
			meta: [for (owner in owners) {name: ":access", params: [macro $p{accessPath(owner)}], pos: pos}].concat([graph(systems, ordered, resources, pos)]),
			kind: TDClass(null, [{pack: ["hxn", "me"], name: "Phases"}]),
			fields: fields,
			pos: pos,
		};
		Context.defineType(definition, "hxn.me.Generated");
		Dump.add(definition);
	}

	// Returns the metadata that adds the plugins, phases, systems and resources of the app to its
	// knowledge graph seed.
	static function graph(systems:Array<System>, ordered:Map<String, Array<System>>, resources:Array<Param>, pos:Position):MetadataEntry {
		var nodes:Array<Graph.GraphNode> = [];
		var named = new Map<String, Bool>();
		function resource(key:String, at:Null<Position>) {
			if (named.exists(key))
				return;
			named.set(key, true);
			var place = at == null ? null : Graph.place(at);
			nodes.push({
				schema: "Resource",
				id: key,
				facts: {file: place == null ? null : place.file, line: place == null ? null : place.line},
				links: {}
			});
		}
		for (r in resources)
			resource(r.key, switch Context.follow(r.type) {
				case TInst(c, _): c.get().pos;
				case TAbstract(a, _): a.get().pos;
				case _: null;
			});
		for (i in 0...PHASES.length)
			nodes.push({schema: "Phase", id: PHASES[i], facts: {position: i}, links: {}});
		var edges:Array<String> = [];
		var after = constraints(systems);
		for (phase in PHASES) {
			var list = ordered.get(phase);
			for (i in 0...list.length) {
				var s = list[i];
				var reads = [], writes = [];
				var links:haxe.DynamicAccess<Array<String>> = {IN_PHASE: [phase], RUNS_AFTER: after.get(s.index).map(other -> other.id)};
				for (p in s.params) {
					if (p.parameter == null) {
						(p.write ? writes : reads).push(p.key);
						continue;
					}
					var edge = p.parameter.edge;
					if (edge != null) {
						if (!edges.contains(edge.relation + " " + edge.target))
							edges.push(edge.relation + " " + edge.target);
						var ids = links.get(edge.relation);
						if (ids == null)
							links.set(edge.relation, ids = []);
						ids.push(edge.id);
						continue;
					}
					for (name in p.parameter.reads) {
						resource(name, null);
						reads.push(name);
					}
					for (name in p.parameter.writes) {
						resource(name, null);
						writes.push(name);
					}
				}
				links.set("READS", reads);
				links.set("WRITES", writes);
				var place = Graph.place(s.pos);
				nodes.push({
					schema: "System",
					id: s.id,
					facts: {
						name: s.name,
						owner: s.owner,
						description: s.description,
						file: place.file,
						line: place.line,
						position: i
					},
					links: links
				});
			}
		}
		for (index => manifest in Registry.plugins()) {
			var adds = [for (s in systems) if (pluginOf.get(s.owner) == manifest.name) s.id];
			nodes.push({
				schema: "Plugin",
				id: manifest.name,
				facts: {
					"class": manifest.plugin,
					description: Registry.description(manifest.name),
					manifest: Graph.relative(manifest.file),
					platforms: manifest.platforms,
					position: index
				},
				links: {REQUIRES: manifest.requires, ADDS: adds}
			});
		}
		edges.sort(Reflect.compare);
		var systemRelations = [
			Graph.relation("IN_PHASE", "Phase", false),
			Graph.relation("RUNS_AFTER", "System"),
			Graph.relation("READS", "Resource"),
			Graph.relation("WRITES", "Resource")
		];
		for (edge in edges) {
			var parts = edge.split(" ");
			if (Lambda.exists(systemRelations, r -> r.name == parts[0]))
				Context.error('two system parameter types give systems the graph relation `${parts[0]}`', pos);
			systemRelations.push(Graph.relation(parts[0], parts[1]));
		}
		var schemas:Array<Graph.GraphSchema> = [
			{name: "Phase", facts: [Graph.fact("position", "int")], relations: []},
			{name: "Resource", facts: [Graph.fact("file", "string", true), Graph.fact("line", "int", true)], relations: []},
			{
				name: "System",
				facts: [
					Graph.fact("name", "string"),
					Graph.fact("owner", "string"),
					Graph.fact("description", "string", true),
					Graph.fact("file", "string"),
					Graph.fact("line", "int"),
					Graph.fact("position", "int")
				],
				relations: systemRelations
			},
			{
				name: "Plugin",
				facts: [
					Graph.fact("class", "string"),
					Graph.fact("description", "string", true),
					Graph.fact("manifest", "string"),
					Graph.fact("platforms", "string[]"),
					Graph.fact("position", "int")
				],
				relations: [Graph.relation("REQUIRES", "Plugin"), Graph.relation("ADDS", "System")]
			}
		];
		return Graph.entry({schemas: schemas, nodes: nodes}, pos);
	}

	static function isEvents(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(_.get() => {pack: ["hxn", "me"], name: "Events"}, _): true;
			case _: false;
		}
	}

	static function list(names:Array<String>):String
		return names.length == 0 ? "nothing" : names.join(", ");
}
#end
