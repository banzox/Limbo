# Umbra: Toward the Light

Umbra is an original atmospheric 2D puzzle-platformer. This build contains the phase 1 and 2 mechanics and atmosphere test room. It opens directly in the room, with visual cues and no tutorial text.

## Run

Import `project.godot` in Godot **4.4**, then press **Play**. The project uses GL Compatibility and targets 60 FPS. Select **Low**, **Med**, or **High** at the top right to change graphics quality. The selected preset is saved locally.

- **Touch** — drag the floating stick on the left. Use the three action buttons on the right to jump, grab, and crouch or dive.
- **Keyboard** — A/D or arrows to move, W/S to climb, Space to jump, Shift/E/F to grab, C or Ctrl to crouch or dive, and R to respawn. F1 toggles telemetry in debug builds and F2 toggles the touch overlay.
- **Gamepad** — left stick or D-pad to move, A to jump, X or RT to grab, and B to crouch or dive.

The eight test areas cover terrain traversal, the crawl tunnel, ledges, the push/pull crate, the ladder, the rope crossing, the submerged basin, and the spike approach to the beacon. On death, the articulated silhouette briefly ragdolls and the boy automatically returns to the last activated checkpoint.

## Android

Configure the Java and Android SDK paths in Godot's editor settings and install the matching **4.4** export templates. Export the **Android ARM64** preset as a debug APK for sideloading or configure a release keystore for distribution. The preset includes only `arm64-v8a` and uses landscape orientation. Signing keys and APKs are ignored by Git.

```sh
godot --headless --export-debug "Android ARM64" /absolute/path/Umbra.apk
```

## Verify

Run from the project root using Godot 4.4.

```sh
godot --headless --editor --import
godot --headless --script res://tests/verify_phase1.gd
godot --headless --script res://tests/verify_phase2.gd
```

The first suite covers movement, rig and foot IK, checkpoints, touch input, and the camera. The second covers the audio, shaders, quality presets, and lighting budget. To render actual GL Compatibility frames on a desktop display, run `godot --fixed-fps 60 --script res://tests/capture_phase1_screenshots.gd`. Captures go to the project's user data directory under `verification_screenshots`.
