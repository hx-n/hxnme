# Hot reload

`hxn me dev` runs an app with hot reload of code and assets. When you save a file, the
running app gets the change and keeps its state. The app runs on Ash. Run the command
in the directory of the program file:

```
cd my-game
hxn me dev
```

It runs `app.hxml`. To run another program file, pass its name. The Ash command is
`ash`, the value of `HXN_ASH`, or the value of `--ash`:

```
hxn me dev tools.hxml --ash ~/ash/ash
```

The command watches these files:

- The Haxe files in the directory of the app and in its class paths, which include
  those of its plugins.
- The files in the assets directory.
- `hxnme.toml` and the program file.

If the app does not compile, the command prints the errors, and the running app stays
as it is. If the app crashes, it starts again after the next change. When the app exits
with status 0, for example because you close its window, the command ends.

## Code hot reload

After a Haxe file changes, the command compiles the app again and hot reloads the new
code. The app loads that code at the start of a frame, so the app keeps its state: the
values of its fields stay, and the next frames run the new functions. One Haxe compiler
stays in memory while the command runs. It compiles again only the modules that a
change affects.

## Asset hot reload

After an asset changes, the command sends the file to the running app. The app decodes
the file again, and the [handles](assets.md) to the asset give the new value. Changed
images show in everything that draws them. Atlases keep their `Region` objects and give
them their new rectangles.

When code and assets change together, the new code starts in the same frame as the new
assets. If a file does not decode, the command prints the error, and the app keeps the
value from before.

## Changes that restart the app

Some changes cannot hot reload, and the command then restarts the app:

- Ash cannot hot reload the new code, for example because a class has a new static
  function.
- `hxnme.toml` or the program file changed.
- The app cannot hot reload the asset. This applies to fonts, to data that hxn-assets
  embeds at compile time, and to files that the app loads without the kernel's
  `Assets`.

The app runs from `bin/<program file>/dev/run`, with the project directory as its
working directory. The check in `tests/dev` runs the command on an app without a
window, and changes its sources and its assets.

## Web development

`hxn me dev web` builds the app with Ash for threaded wasm and serves it on the local
machine. Open the address that the command prints:

```
hxn me dev web
```

To use another program file or port, pass them to the command:

```
hxn me dev web tools.hxml --port 8081 --ash ~/ash/ash
```

The command watches the same sources, assets, project file and program file as the
desktop command. After a successful build, the page reloads with the new code and
assets. A page reload starts the app again and resets its state. The web command
rebuilds through `hxn build` and does not keep a warm Haxe compiler.

If a build fails, the command prints the errors and keeps serving the previous
successful build. If the first build fails, the page waits for a successful build.
The server listens on `127.0.0.1` and sends the headers that threaded wasm needs.
Press Ctrl-C in the terminal to stop the command and server.

The web check in `tests/dev` runs with `hxn run hl app.hxml --vm ash -- web`.
It needs Node 22 or later and Chrome. `HXN_BROWSER` selects another Chrome command.

## Android development

`hxn me dev android` runs the app on the Android device or emulator that `adb`
reaches:

```
hxn me dev android
```

To use another program file, pass its name. If more than one device is connected, set
`ANDROID_SERIAL` to choose one:

```
ANDROID_SERIAL=emulator-5554 hxn me dev android tools.hxml --ash ~/ash/ash
```

The command builds the app with `hxn build` for the device, installs the APK and starts
it. The app holds the Ash VM, as `ash --hot-reload` does on the desktop, so it can load
new code while it runs. The app's output goes to the terminal. The app must use the
window plugin, whose host starts the app on Android. The command needs the Android SDK
under `ANDROID_HOME`, the Android NDK that Ash links with, and Ash 0.1.28 or later.

The command watches the same sources, assets, project file and program file as the
desktop command, and compiles each change on one Haxe compiler first. It sends changes
to the running app through `adb reverse`:

- After the code changes, the app gets the new bytecode, writes it over its program
  file and loads it at the start of a frame. The app keeps its state, as on the desktop.
- If Ash cannot reload a change, the command restarts the app, which runs the new code.
  A restarted app runs the code it got last, so it needs no new install.
- After an asset changes, the app loads it in place, as on the desktop.
- After `hxnme.toml`, the program file or an asset that the code embeds changes, the
  command builds the app again, installs it and restarts it.
- If the app ended, the next change starts the app again and sends it the new code and
  each asset that changed after the install.

If the app does not compile, the command prints the errors, and the app on the device
stays as it is. Press Ctrl-C in the terminal to stop the command. The app keeps running
on the device.

## iOS development

`hxn me dev ios` runs the app in the booted iOS simulator:

```
xcrun simctl boot "iPhone 15 Pro"
hxn me dev ios
```

To use another program file, pass its name:

```
hxn me dev ios tools.hxml --ash ~/ash/ash
```

The command builds the app with `hxn build` for the simulator, installs it and starts
it. The app holds the Ash VM, as `ash --hot-reload` does on the desktop, so it can load
new code while it runs. The app's output goes to the terminal. The app must use the
window plugin, whose host starts the app in UIKit. The command runs on macOS with Xcode,
and needs Ash 0.1.27 or later.

The command watches the same sources, assets, project file and program file as the
desktop command, and compiles each change on one Haxe compiler first. The app connects
to the command on the loopback address, which the simulator shares with the Mac:

- After the code changes, the app gets the new bytecode, writes it over its program
  file and loads it at the start of a frame. The app keeps its state, as on the desktop.
- If Ash cannot reload a change, the command restarts the app, which runs the new code.
  A restarted app runs the code it got last, so it needs no new install.
- After an asset changes, the app loads it in place, as on the desktop.
- After `hxnme.toml`, the program file or an asset that the code embeds changes, the
  command builds the app again, installs it and restarts it.
- If the app ended, the next change starts the app again and sends it the new code and
  each asset that changed after the install.

If the app does not compile, the command prints the errors, and the app in the
simulator stays as it is. Press Ctrl-C in the terminal to stop the command and the app.
