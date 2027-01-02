# Systems

Systems are static functions with `@:system`. The annotation specifies
the phase of the system, and it can specify the systems that run before or
after it. In this example, `Physics` is a class of systems, and `Bodies` is a
resource class of the app:

```haxe
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.Time;

class Movement {
	@:system(Update, after = Physics, description = "Moves each body by its velocity")
	static function move(time:Res<Time>, bodies:ResMut<Bodies>) {
		for (i in 0...bodies.count)
			bodies.x[i] += bodies.vx[i] * time.delta;
	}
}
```

Each frame runs its phases in this order:

| Phase | Runs |
|---|---|
| `Start` | One time, after the plugins start. |
| `Begin` | One time in each frame, before `Fixed`. Plugins turn the events of the platform into state here, such as the state of the keys. |
| `Fixed` | One time for each fixed step. Each fixed step is a constant interval of time, `app.step` times a second. One frame can run this phase zero or more times. |
| `Update` | One time in each frame. |
| `Render` | One time in each frame, after `Update`. Rendering plugins draw the frame in this phase. |

Three phases run between frames. Android and iOS move an app to the
background and back, which runs the first two:

| Phase | Runs |
|---|---|
| `Suspend` | One time when the app goes to the background. No frame runs until `Resume`. Save the game here, because the platform can close the app before it comes back. |
| `Resume` | One time when the app comes back, before `Begin` of the next frame. |
| `Quit` | One time, after the last frame. Close here what your systems hold outside the heap, such as GPU textures and fonts. |

| Key | Meaning |
|---|---|
| `after`, `before` | One name, or an array of names. Each name is a system (`move`, `Movement.move`) or a class of systems (`Movement`, `game.Movement`). For a class, the constraint applies to each of its systems in the same phase. |
| `description` | What the system does. The kernel records it with the system. |

Systems get their resources as parameters. Each resource is the one
instance of a type that all systems of an app share. The type is a class
with a constructor that takes no arguments, or an abstract with a static
`create()`. The schedule calls `create()` with the resource type as the
expected type, so the abstract can read its type parameters at compile time.
`Res<T>` reads `T`. `ResMut<T>` reads and writes `T`. Both forward the
fields of `T`, and convert to `T`. The kernel records the reads and the
writes of each system from these parameter types, and the dump shows them.

`hxn.me.AllMut<T>` holds every resource of the app that is a `T`, or an
abstract over `T`. Systems that update all resources of one kind take it. For
example, hxnme-input takes `AllMut<InputState>` to update each `Input<A>`.
The system reads and writes each resource that it holds:

```haxe
@:system(Begin)
static function read(devices:Res<Devices>, sets:AllMut<InputState>)
	for (set in sets)
		set.update(devices);
```

Systems can also take the system parameter types of plugins, such as
`Query<...>` and `Commands` of
[hxnme-entities](../../hxnme-entities/README.md). The schedule creates one
instance of each type, and passes it to each system that takes it.
[Plugins](plugins.md#system-parameter-types) describes how a plugin
declares one.

`hxn.me.Events<T>` is a resource that holds a queue of events of type `T`.
Systems with `ResMut<Events<T>>` push events, and systems with
`Res<Events<T>>` read them, for example with a `for` loop. The schedule
clears each queue at the end of the frame, after `Render`. So an event
stays readable until the end of the frame in which a system pushes it.
Order the readers after the writers with `after` or `before`.

The app passes the classes that hold its systems to `App.run`. Each plugin
lists its classes of systems on its plugin class, with
`@:systems(Broadphase, Solver)`. The static functions of the plugin class
can also be systems.

At compile time, the kernel generates the class `hxn.me.Schedule`. Its
constructor creates the resources, and its fields `time`, `lifecycle` and
`display` hold the kernel resources. It has one method for each phase:
`start()`, `fixed()`, `update()`, `render()` and `quit()`, for example. Each method calls every
system of its phase one time, with a direct call. The order obeys every
`after` and `before`. Where no constraint applies, the systems of the
plugins come first, in the order that the plugins start. The systems of the
app come next, in the order that the app passes their classes. `Quit` runs
its systems in the reverse of that order: first the app, then the kernel,
which closes the loaded assets, and then each plugin before the plugins that
it requires. The dump also
shows this class, with the reads, the writes and the description of each
system. The kernel also writes them to the app's
[knowledge graph seed](knowledge-graph.md), with the source file and line
of each system.

Each of these is a compile error that points at the annotation:

- The constraints make a cycle.
- The constraint refers to no system, or to a system in another phase.
- The name matches more than one class or system.
- The phase does not exist.
- The parameter is not a resource, and not a system parameter type.
- The resource type is not a class with a constructor that takes no
  arguments, and not an abstract with a static `create()`. The same applies
  to each argument of the constructor of a system parameter type.

## Declared access

The parameters of a system declare what the system reads and writes. After
typing, the kernel checks the body of each system. Each of these is a
compile error that points at the write:

- The system writes through a `Res<T>`, or calls a function that does. Take
  the resource as `ResMut<T>`.
- The body of the system writes to a public static field, or to a static
  field of another class. Keep the value in a resource.

Writes are assignments to fields and elements, property setters, and the
methods of arrays, maps and bytes that change them, such as `push` and
`set`. The check includes what the body reaches through a local variable or a
closure, and it follows calls into other functions. Methods that keep a
result for later, such as one that makes an object on its first call, write
too.

Each of these ends the search: a function in a variable, a `Dynamic` value, an
interface, an override, the object that a function returns, the standard
library, and the native libraries of hxn.

The kernel finds five effects in the same way: `Blocking`, `Clock`, `Frame`,
`Random` and `IO`. Each of these is a compile error that points at the call:

- The system runs in `Begin`, `Fixed`, `Update` or `Render`, and waits. For
  example, it calls `await()` on a future, `Sys.sleep`, or `wait` on a lock.
  Waiting stalls the frame, and a browser cannot wait. Take the result of a
  future with `then()`.
- The system runs in `Fixed` and reads the clock, for example with
  `Sys.time()`, `haxe.Timer.stamp()` or `Date.now()`. Use `step` and
  `fixedElapsed` of `hxn.me.Time`.
- The system runs in `Fixed` and reads `delta`, `elapsed`, `alpha`, `frame` or
  `steps` of `hxn.me.Time`. These depend on the lengths of the frames. Use
  `step` and `fixedElapsed` here too.
- The system runs in `Fixed` and calls `Math.random()` or `Std.random()`. Keep
  a generator that starts from a seed in a resource.

Fixed steps that keep to these rules give the same result each time that they
run with the same input. Functions that a system gives to a thread or to a
future run later, so their effects do not count.

`@:hxnme.effects` on a function declares its effects, and the kernel uses
them in place of what the body does. It also declares the effects of a
function that the search cannot follow, such as one of an interface. On a
variable field, it declares the effects of reading the field. Without
arguments, it declares that there are none:

```haxe
interface Storage {
	@:hxnme.effects(Blocking, IO)
	function save(text:String):Void;
}

class Seed {
	// The seed is random on purpose. The steps that use it are not.
	@:hxnme.effects()
	public static function next():Int
		return Std.random(1 << 30);
}
```

Systems can keep state in the private static fields of their own class. The
parameters do not show that state.

Compile with `-D hxnme_effects` to get a warning for each of these:

- Two systems of a phase use the same resource or component, at least one
  writes it, and no `after` or `before` orders them. The warning specifies
  the system that runs first. Systems of one class keep their declaration
  order, so the report leaves those pairs out. It also leaves out two systems
  that both write through a parameter that applies its changes later, such as
  `Commands`.
- The system writes to private static fields of its own class, or calls a
  function that writes to static fields. The warning lists the fields.
- The system runs in a phase of the frame, and uses files, processes or the
  network.

## Timers

`hxn.me.Timer` counts seconds towards a duration. Keep each timer in a
resource or in a field, so that it counts across frames. Each call to
`tick` adds the seconds of a frame, and returns the number of times that
the timer reached its duration:

```haxe
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.Time;
import hxn.me.Timer;

class Spawner {
	public final timer = new Timer(2, true);

	public function new() {}
}

class Waves {
	@:system(Update)
	static function spawn(time:Res<Time>, spawner:ResMut<Spawner>) {
		for (_ in 0...spawner.timer.tick(time.delta))
			trace("a new wave");
	}
}
```

A repeating timer starts again each time that it reaches its duration, and
keeps the seconds past the duration. A timer that does not repeat stops at
its duration, and sets `done`. `elapsed`, `remaining` and `progress` give
the state of a timer. `paused` stops the count, and `reset()` starts the
timer again from 0. A timer allocates nothing as it counts.

`hxn.me.math.Ease` maps a progress from 0 to 1 to the point of an easing
curve, such as `Ease.QuadOut.apply(timer.progress)`.
[hxnme-tween](../../hxnme-tween/README.md) uses the same curves to animate
the components of entities.
