package hxn.me.render2d;

import hxn.me.Events;
import hxn.me.ResMut;

/**
	`SpriteSystems` ends the tweens of `Sprites` that reached their values,
	in `Update`. It writes their end values into the store and sends their
	`SpriteTweenFinished` events. Systems that read the events run after it,
	with `after = hxn.me.render2d.SpriteSystems`.
**/
class SpriteSystems {
	@:system(Update, description = "Ends the tweens of sprites that reached their values, and sends their events")
	static function settle(sprites:ResMut<Sprites>, finished:ResMut<Events<SpriteTweenFinished>>)
		(sprites : Sprites).settle(finished);
}
