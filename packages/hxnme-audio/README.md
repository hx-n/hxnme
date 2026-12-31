# hxnme-audio

hxnme-audio plays the sound effects and the music of your hxnme app. Sounds
play from memory, and music streams with fades and loops. Mixer buses set
the volume of groups of sounds. The plugin uses
[hxn-audio](https://github.com/hx-n/hxn-audio), which plays through the
audio device of each platform.

## Setup

Add the plugin to the `hxnme.toml` colocated with your app's program file:

```toml
plugins = ["hxnme-audio"]
```

Import the plugin's types from `hxn.me.audio`.

## Sounds

Declare each WAV file in an [asset class](../hxnme/docs/assets.md), as a
`Sound` or as `Music`. Systems take `ResMut<Audio>` to play them:

```haxe
import hxn.me.Asset;
import hxn.me.AssetRef;
import hxn.me.Assets;
import hxn.me.ResMut;
import hxn.me.audio.Audio;
import hxn.me.audio.Music;
import hxn.me.audio.Sound;

@:build(hxn.me.Assets.build())
class GameAssets {
	@:asset("coin.wav")
	public static var Coin:AssetRef<Sound>;

	@:asset("theme.wav")
	public static var Theme:AssetRef<Music>;
}

class Sounds {
	static var coin:Null<Asset<Sound>>;

	@:system(Start)
	static function load(assets:ResMut<Assets>, audio:ResMut<Audio>) {
		assets.load(GameAssets.Coin).then(asset -> coin = asset);
		assets.load(GameAssets.Theme).then(asset -> audio.playMusic(asset.value, {fade: 2}));
	}

	@:system(Update)
	static function collect(audio:ResMut<Audio>) {
		if (coin != null && Coins.collected)
			audio.play(coin.value, {gain: 0.6, rate: 0.9 + Math.random() * 0.2});
	}
}
```

`Sound` holds its samples decoded, so it starts at once and can play many
times at the same time. `Music` keeps the file, and `Audio` decodes it as it
plays. WAV files have 8, 16, 24 or 32-bit samples or 32-bit float samples,
in mono or stereo.

`play` takes these options:

| Option | What it does |
|---|---|
| `gain` | The volume, from 0 to 16. 1 plays the samples as they are, and is the default. |
| `pan` | The place between the speakers, from -1 for the left to 1 for the right. 0 by default. |
| `rate` | The speed, from 0.01 to 8, which also changes the pitch. 2 is one octave higher. 1 by default. |
| `looping` | True to repeat the sound until you stop it. False by default. |
| `bus` | The bus that the sound plays on. `Sounds` by default. |

`play` returns a `Voice`, which identifies the sound while it plays:

```haxe
engine = audio.play(motor.value, {looping: true});
audio.setVoiceRate(engine, 0.5 + speed);
audio.stop(engine);
```

`setVoiceGain`, `setVoicePan` and `setVoiceRate` change a sound that plays,
and `plays` returns whether it still plays. `Voice` is a number, so keep it
in a component or a field and release nothing. After its sound ends, the
methods ignore it. If all voices are in use, `play` returns `Voice.NONE`,
which the methods also ignore. `stopSounds` stops every sound.

## Music

`playMusic` replaces the music that plays. With `fade`, the music before
gets quieter over the same seconds:

```haxe
audio.playMusic(battle.value, {fade: 1.5});
audio.stopMusic(3);
```

Its options are `gain`, `fade`, `bus`, which is `Music` by default, and
`looping`, which is true by default. `stopMusic` takes the seconds of the
fade, and stops the music at once without them. `musicPlays` is true until
the music ends or starts to fade out.

## Buses

Each sound plays on a bus, and each bus mixes into `Master`. Set the volume
of a bus for the sliders of a settings menu:

```haxe
audio.setGain(Music, 0.4);
audio.setGain(Sounds, 0.8);
audio.setGain(Master, 0); // mutes the app
```

`Bus.at` gives the buses of your own, from 3:

```haxe
static inline final VOICES = Bus.at(3);
```

`setLowpass(bus, hertz)` lets only low frequencies through, such as for
sound under water, and 0 turns the filter off. `route(bus, into)` mixes a
bus into another one, so that the gain and the filter of that bus apply to
both.

## Pausing

`pause` holds the sounds and the music, such as for a pause menu, and
`resume` continues them. While the app is in the background, the plugin
pauses the sound itself.

Browsers play no sound before the first click or key in the web page. Until
then, `play` starts only looping sounds, and those and the music are heard
from that click.

## Settings

The `[audio]` table of `hxnme.toml` has these keys:

| Key | What it sets |
|---|---|
| `audio.device` | False to run the app without an audio device, such as in a test. True by default. |
| `audio.rate` | The sample rate of the mixer in hertz. 48000 by default. |
| `audio.voices` | The number of sounds that can play at a time, from 1 to 488. 64 by default. |
| `audio.buses` | The number of buses, from 3 to 64. 8 by default. |

Without a device, or with `audio.device = false`, the sounds play into
nothing at the speed of the app's clock. So `plays` and `musicPlays` change
as they do with a device. `audio.silent` is then true.

## Checks

```
cd tests/sounds && hxn check hl cpp cppia app.hxml
```

The check plays sounds and music without a device, and makes sure that they
start, loop, fade, pause and end.

## Licenses

[third-party/NOTICES.md](third-party/NOTICES.md) lists the code that the
plugin depends on.
