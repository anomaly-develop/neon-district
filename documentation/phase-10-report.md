# Phase 10 — Optimisation, Windows Export and Release

## 10.1 Performance

Audited hot paths and changed only what measurement justified:

| Area | Finding | Action |
| --- | --- | --- |
| HUD labels | rebuilt 3-6 strings every frame | throttled to 10 Hz (values are unreadable faster) |
| Enemy separation | O(n²) over 7 agents | already throttled to 8 Hz, left as is |
| Bullet collision | one raycast per bullet per frame | required for correctness, left as is |
| Muzzle/impact effects | short-lived nodes per shot | acceptable at these rates, left as is |
| Weapon audio | `load()` per shot | cached by ResourceLoader, no change needed |
| Resource loads | textures loaded on equip, not per frame | already correct |

Measured with `tools/benchmark.tscn` (420 sampled frames after a 60-frame warmup):

```
avg script+physics: 1.936 ms/frame
nodes: 184   objects: 2130
```

**This is logic cost, not frame rate.** Headless has no renderer, so it cannot
measure GPU time; the 1920×1080 target was not verified by measurement. What the
number does show is that gameplay logic leaves ~14 ms of a 16.6 ms frame for
rendering on the test machine.

## 10.2 Resolution and display

- HUD uses corner anchors (score/combo top-left, kills/timer top-right,
  health/ammo bottom-left, objective centred) instead of absolute positions, so
  `canvas_items` stretch keeps it in the right place at any aspect.
- Automated: anchors asserted, and a HUD instance laid out inside a
  **1366×768 SubViewport** puts the right edge at x=1342 (viewport − 24), which is
  the expected result for a right-anchored element.
- Base viewport is 1920×1080 with `canvas_items` / `expand`; the window opens at
  1280×720 and can be resized or set fullscreen from Settings.

**Not verified:** actual rendering at 1920×1080, 1600×900, 1366×768, fullscreen
and windowed. That requires a display; see "Manual testing status".

## 10.3 Save system

| Case | Behaviour | Test |
| --- | --- | --- |
| Missing settings file | defaults | covered |
| Corrupted settings file | defaults restored explicitly | covered |
| Missing high-score file | empty list | covered |
| Corrupted high-score file | empty list, no crash | covered |
| Valid settings | round-trip of volumes, lead, shake, resolution | covered |
| Valid high scores | written, sorted, reloaded, score matches summary | covered |

All writes go to `user://` (`%APPDATA%\Godot\app_userdata\NEON DISTRICT\`), never
to the installation directory.

## 10.4 Windows export

Configured in `export_presets.cfg`:

- Preset **Windows Desktop**, x86_64, embedded PCK.
- Output `release/NEON_DISTRICT.exe`.
- Icon `res://assets/ui/icon.png` (generated), product name/description set.
- `release/*` excluded from the exported resource set; `release/.gdignore` keeps
  Godot from importing the output folder.

**Status: exported configuration validated, executable NOT produced.**
`--export-release` fails with:

```
No export template found at the expected path:
C:/Users/Axioo Pongo/AppData/Roaming/Godot/export_templates/4.7.2.stable/windows_debug_x86_64.exe
No export template found at the expected path:
C:/Users/Axioo Pongo/AppData/Roaming/Godot/export_templates/4.7.2.stable/windows_release_x86_64.exe
```

The template directory exists but is empty. A download of the official
`Godot_v4.7.2-stable_export_templates.tpz` (1.28 GB) was attempted and measured at
~111 KB/s, which would take hours, so it was abandoned rather than left running.

The resource side *was* validated: `--export-pack` produced a 0.46 MB pack and the
log confirms the mission scene, player, HUD, tileset, score config, icon, combat
music and rain ambience are all included.

### Manual steps to finish the build

1. Download `Godot_v4.7.2-stable_export_templates.tpz` from
   <https://godotengine.org/download/archive/4.7.2-stable/>.
2. Either use **Editor → Manage Export Templates → Download and Install**, or
   extract the `.tpz` (it is a zip) and copy its `templates/*` contents into
   `%APPDATA%\Godot\export_templates\4.7.2.stable\`.
3. Confirm `windows_release_x86_64.exe` and `windows_debug_x86_64.exe` exist in
   that folder.
4. From the project root:
   `godot --headless --path . --export-release "Windows Desktop" "release/NEON_DISTRICT.exe"`
5. Launch the exe and run the manual checklist in 10.6.

## 10.5 Release structure

```
release/
├── README.txt      (description, controls, requirements, saves, limitations)
├── LICENSES.txt    (Godot MIT, Open Sans OFL, build-time tools, no third-party assets)
├── .gdignore
└── NEON_DISTRICT.exe   ← missing: blocked on export templates
```

## 10.6 Final testing

Automated, on the project:

- **263 checks, 0 failed**, exit code 0.
- Headless boot of `scenes/main/main.tscn`: no errors. One warning remains at
  process exit (`2 ObjectDB instances leaked`), traced to a looping
  `AudioStreamWAV` playback still alive during teardown; it does not occur during
  play and does not affect the game.
- Export pack includes every scene, audio file and resource referenced by the
  game.

**Manual testing status: NOT PERFORMED.** There is no interactive display and no
Windows runtime in this environment, so the following are unverified:

1. Exe launches and the menu renders.
2. New Game → briefing → mission.
3. Movement feel and mouse aim at each resolution.
4. Combat, enemy AI, audio mix.
5. Mission completion, rank reveal, retry.
6. Settings persistence across a real restart.
7. High scores persisting in the user directory.
8. Clean exit.

## 10.7 Known issues

- Windows executable not produced (missing export templates); pack export proves
  the configuration and resource set.
- No interactive or GPU performance verification.
- Art and audio remain procedural placeholders.
- Enemies avoid each other locally but do not coordinate as a group.
- One mission; leaderboard is global; no gamepad support.
- Headless exit leak warning from looping audio playback (shutdown only).
