# Umbra: Toward the Light

Umbra is an original atmospheric 2D puzzle-platformer. Niran is the lantern courier, with an original painted teal coat, copper scarf, and a joint-driven costume. Begin or continue from the title screen and cross the eight areas of the existing room to restore the beacon. A giant pursuer returns in the forest, on the bridge and at the flooded basin. Crawl into the tunnel refuge so the falling slab catches its arm. Use the crate to tension the bridge mechanism, then pull the handle from the stone bank to drop the span under the giant. Dive under the flooded arch, breathe in the air pocket and turn the valve to seal the giant behind the rear grate while lifting the exit. Water from the opened sluice drives a timed spike bed on the last approach. Five lanterns save your position, and the three optional embers remain recovered after defeat or a return to the title.

Painted landscapes crossfade behind the six depth layers as Niran moves between the forest, aqueduct, grotto and sanctuary. Each region has its own ambience. The score develops into an eighteen-second theme near the beacon, and the world mix muffles gradually while Niran dives. The giant, chain and sluice use positional sound.

## Run

Import `project.godot` in Godot **4.4**, then press **Play**. Umbra uses GL Compatibility, targets 60 FPS, and includes Low, Medium, and High graphics profiles. Settings on the title and pause screens also control frame rate, audio, camera shake, and vibration.

- **Touch** — drag the floating stick on the left. The right-side buttons jump, grab, and crouch or dive. Tap the pause icon to retry the checkpoint, open settings, or return to the title.
- **Keyboard** — A/D or arrows to move, W/S to climb, Space to jump, Shift/E/F to grab, C or Ctrl to crouch or dive, Esc to pause, and R to respawn. F1 toggles telemetry in debug builds and F2 toggles the touch overlay.
- **Gamepad** — left stick or D-pad to move, A to jump, X or RT to grab, B to crouch or dive, and Start to pause.

## Android

Configure the Java and Android SDK paths in Godot's editor settings and install the matching **4.4.1** export templates. Use **Android ARM** for `arm64-v8a` and `armeabi-v7a` devices, or **Android Intel** for `x86_64` and `x86`. The APKs share a package ID and can update the existing installation when signed with the same key.

Godot 4.4 lists Android 6.0 and OpenGL ES 3.0 as the baseline for GL Compatibility exports. The stock 4.4.1 Android templates use 4 KB native page alignment. [Godot requirements](https://docs.godotengine.org/en/4.4/about/system_requirements.html) · [Android page-size requirements](https://developer.android.com/guide/practices/page-sizes)

The app supports both landscape directions. It fits a bounded viewport inside unusually narrow or wide windows and keeps touch buttons, menus and the oxygen indicator inside Android's safe area. The default mobile profile uses simple water shading and static lighting. **Startup Recovery** is selected automatically on 32-bit builds or after interrupted startup, unless the player has chosen a preference. It caps the world viewport at 1152 × 648 and rendering at 30 FPS, and reduces background detail. The option is available in the title settings. The Android Back gesture pauses or resumes play. **Copy Startup Report** includes startup timings, lifecycle events and the most recent Android process exit when available. Signing keys and APKs are ignored by Git.

```sh
godot --headless --export-debug "Android ARM" /absolute/path/Umbra-ARM.apk
godot --headless --export-debug "Android Intel" /absolute/path/Umbra-Intel.apk
```

## Verify

Run from the project root using Godot 4.4.

```sh
godot --headless --editor --import
godot --headless --script res://tests/verify_phase1.gd
godot --headless --script res://tests/verify_phase2.gd
godot --headless --script res://tests/verify_journey.gd
godot --headless --script res://tests/verify_continuous_route.gd
godot --headless --script res://tests/verify_puzzles.gd
godot --headless --script res://tests/verify_mobile_startup.gd -- --mobile-profile
godot --script res://tests/verify_screen_layout.gd -- --mobile-profile
godot --script res://tests/verify_continuous_route.gd -- --touch --mobile-profile
```

The suites cover the rig, movement, touch, audiovisual effects, graphics profiles, and the journey from title to beacon. The continuous route starts from the title with the sound muted and camera shake disabled. It clears all three traps and the waterwheel without teleporting, respawning or picking up embers. The touch run sends screen events through the on-screen joystick and buttons. To capture real GL Compatibility frames, run `godot --script res://tests/verify_journey.gd -- --capture` on a desktop display. The captures are saved in the project's user data directory.
