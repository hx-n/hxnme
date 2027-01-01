package hxn.me;

/**
	`Phase` lists the phases of a frame, in the order that they run, and the
	phases that run between frames, `Suspend`, `Resume` and `Quit`. Each system
	specifies its phase in `@:system`, for example `@:system(Update)`.
	The schedule that hxnme generates at compile time has one method for each
	phase.
**/
enum abstract Phase(Int) {
	/** Runs once, after the plugins start. **/
	var Start;

	/** Runs once a frame, before `Fixed`. Plugins turn platform events into state here. **/
	var Begin;

	/** Runs once for each fixed time step. One frame can run it zero or more times. **/
	var Fixed;

	/** Runs once a frame. **/
	var Update;

	/** Runs once a frame, after `Update`. Its systems record the drawing. **/
	var Render;

	/** Runs once when the platform puts the app in the background. No frame runs until `Resume`. Systems pause devices and save the game here. **/
	var Suspend;

	/** Runs once when the app comes back from the background, before `Begin` of the next frame. **/
	var Resume;

	/**
		Runs once, after the last frame. Systems close here what the app holds
		outside the heap, such as GPU textures. Where no constraint applies,
		this phase runs its systems in the reverse of the order of the other
		phases. The systems of the app come first, then the assets close, and
		each plugin comes before the plugins that it requires. Android and iOS
		can end an app without it, so save the game in `Suspend`.
	**/
	var Quit;
}
