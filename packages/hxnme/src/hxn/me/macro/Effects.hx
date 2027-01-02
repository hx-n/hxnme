package hxn.me.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

using haxe.macro.TypedExprTools;

/**
	`Effects` makes sure that the body of each system keeps to the access that
	its parameters declare. Systems cannot write through a `Res<T>`, and cannot
	write to a static field, except to a private one of their own class. They
	cannot wait in a phase of the frame. In `Fixed`, they cannot read the clock
	or what depends on the lengths of frames, and cannot use unseeded random
	numbers.

	`Writes` finds the writes of a function, and follows the calls that it
	makes. Writes that the system itself makes to a static field are errors.
	`-D hxnme_effects` warns about the other static fields that a system
	writes, about files and the network in a phase of the frame, and about the
	systems that `Scheduler` finds without an order.
**/
class Effects {
	static final FRAME = ["Begin", "Fixed", "Update", "Render"];

	/** Tells whether the app compiles with `-D hxnme_effects`. **/
	public static function reported():Bool
		return Context.defined("hxnme_effects");

	/** Checks each of `systems` after the compiler typed its body. **/
	public static function check(systems:Array<{id:String, owner:String, name:String, phase:String}>) {
		var checked = false;
		Context.onAfterTyping(_ -> {
			if (checked)
				return;
			checked = true;
			for (system in systems)
				switch Context.getType(system.owner) {
					case TInst(_.get() => c, _):
						var field = Lambda.find(c.statics.get(), f -> f.name == system.name);
						if (field != null)
							checkSystem(system.id, system.phase, c, field);
					case _:
				}
		});
	}

	static function checkSystem(id:String, phase:String, owner:ClassType, field:ClassField) {
		var args = switch field.expr() {
			case {expr: TFunction(f)}: f.args;
			case _: return;
		}
		// One inline call can make several writes at one place.
		var done = new Map<String, Bool>();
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
		// The static fields that the system writes, by the function that writes them, with the first place.
		var statics:Array<{through:Null<String>, fields:Array<String>, pos:Position}> = [];
		for (write in Writes.of(owner, field)) {
			var through = write.through == null ? "writes" : 'calls ${write.through}, which writes';
			switch write.to {
				case Arg(i):
					switch Context.follow(args[i].v.t) {
						case TAbstract(_.get() => {pack: ["hxn", "me"], name: "Res"}, [t]):
							var type = TypeTools.toString(t);
							report('$id $through through `${args[i].v.name}`, which it takes as Res<$type>: take it as ResMut<$type>', write.pos, true);
						case _:
					}
				case Static(c, f):
					var own = !f.isPublic && c.module == owner.module && c.name == owner.name;
					if (write.through == null && !own)
						report('$id writes to the static field ${Writes.name(c, f)}, which its parameters do not declare: keep the value in a resource, and take it as ResMut<T>',
							write.pos, true);
					else {
						var entry = Lambda.find(statics, s -> s.through == write.through);
						if (entry == null)
							statics.push(entry = {through: write.through, fields: [], pos: write.pos});
						var name = Writes.name(c, f);
						if (!entry.fields.contains(name))
							entry.fields.push(name);
					}
				case Uses(effect, source):
					var message = '$id runs in $phase and ${write.through == null ? "" : 'calls ${write.through}, which '}$source:';
					switch effect {
						case Blocking if (FRAME.contains(phase)):
							report('$message a frame cannot wait. Take the result of a future with then(), or wait in another phase', write.pos, true);
						case Clock if (phase == "Fixed"):
							report('$message fixed steps cannot read the clock. Use step and fixedElapsed of hxn.me.Time', write.pos, true);
						case Frame if (phase == "Fixed"):
							report('$message fixed steps cannot depend on the lengths of frames. Use step and fixedElapsed of hxn.me.Time', write.pos, true);
						case Random if (phase == "Fixed"):
							report('$message fixed steps need random numbers from a seed. Keep the generator in a resource', write.pos, true);
						case IO if (reported() && FRAME.contains(phase)):
							report('$message files, processes and the network can stall the frame', write.pos, false);
						case _:
					}
				case This | Other:
			}
		}
		if (reported())
			for (entry in statics) {
				var through = entry.through == null ? "writes" : 'calls ${entry.through}, which writes';
				report('$id $through to static fields that its parameters do not declare: ${entry.fields.join(", ")}', entry.pos, false);
			}
	}
}
#end
