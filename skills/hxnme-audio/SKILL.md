---
name: hxnme-audio
description: Play sound effects and music in hxnme apps with the hxnme-audio haxelib (package `hxn.me.audio`), on HashLink, Ash, hxcpp, CPPIA and wasm. Use it for an app that plays, loops, pans or stops sounds, streams music with fades, sets the volume of mixer buses, or pauses its sound. Use it also for changes to the plugin.
---

# hxnme-audio

## Setup

```toml
plugins = ["hxnme-audio"]

[audio]
device = true  # false runs without a device, such as in a test
rate = 48000
voices = 64    # sounds at a time, 1 to 488
buses = 8      # 3 to 64
```

## Assets

WAV files (8, 16, 24 or 32-bit PCM, or 32-bit float, in mono or stereo) load as
`AssetRef<Sound>`, decoded in memory for effects, or `AssetRef<Music>`,
decoded as it plays.

## Audio

Systems take `ResMut<Audio>`.

```haxe
var voice = audio.play(coin.value, {gain: 0.6, pan: -0.5, rate: 1.1, looping: false, bus: Sounds});
audio.setVoiceGain(voice, 0.3); // also setVoicePan, setVoiceRate
if (audio.plays(voice)) audio.stop(voice);
audio.playMusic(theme.value, {fade: 2}); // also gain, looping (true by default), bus
audio.stopMusic(1.5);
audio.setGain(Master, 0);
audio.setLowpass(Music, 800); // 0 turns it off
audio.route(Bus.at(3), Sounds);
audio.pause(); audio.resume();
```

- `Voice` is a number with a slot and a generation. Copy it freely, and
  release nothing. The methods ignore the voice of a sound that ended, and
  `Voice.NONE`, which `play` returns when no voice is free.
- `Bus.at(i)` from 3 gives the app's own buses. `Master`, `Music` and
  `Sounds` are 0, 1 and 2. Each method throws for a bus that the mixer does not have.
- `musicPlays` is false while the last music fades out. `playing` is the
  number of sounds, without the music. `silent` is true without a device.
- In a browser, `play` starts only looping sounds before the first click
  or key.

## How it works

`Audio` owns every `hxn.audio.AudioVoice` in a slot, and closes each one
after it ends. Nothing depends on a garbage collector. `Track` streams one
piece of music: each frame, `AudioSystems.update` (phase `Render`) decodes
`Wave` frames into an `AudioStream` and moves the fade. The `Suspend` and
`Resume` systems pause the output while the app is in the background. Without
a device, `AudioOutput.offline` is rendered by the frame's `time.delta`, so
sounds end on time. Every quarter of a second, `Audio.watch` reads the
state of the device, and opens the default device again after a loss.

## Checks

```
cd tests/sounds && hxn check hl cpp cppia app.hxml --vm ash
```

`tests/sounds` runs with `audio.device = false`, so it needs no audio
device. It prints only yes or no for each expectation, because the time of
the frames differs between runs.

Follow the
[hxnme agent rules](https://github.com/hx-n/hxnme/blob/main/AGENTS.md) and the
[kernel skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme/SKILL.md).
