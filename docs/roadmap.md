# Roadmap

Background and measurements: [findings.md](findings.md).

## Status

| Part | State |
|---|---|
| Input, movement, look, button presets | Done |
| Weapon wheel, menu cursor, D-pad navigation | Done |
| Physgun and toolgun controls | Done |
| Controller spawn menu | Props, entities, weapons, NPCs, vehicles |
| Settings menu | General, buttons and presets, DualSense and Xbox. 3D model of the pad with the selected button highlighted |
| Rumble | HL2 weapons, explosions, energy balls, gravity gun |
| Xbox impulse triggers | Done, tested on an Xbox Series X over USB: same profiles as adaptive triggers: pull buzz, per-shot kicks, auto rise, hold; low-ammo boost |
| DualSense audio haptics over USB | Same events as rumble, plus reloads |
| DualSense adaptive triggers | HL2 weapons |
| DualSense haptics over Bluetooth | Streaming works in a test, not used by the addon |
| Aim assist | Not started |
| Weapon bases, vehicles | Not started |

Not tested yet: dedicated servers, Xbox 360 pads, a DualSense on a cable without DSX.

## Decisions

| Topic | Choice | Reason |
|---|---|---|
| Input backend | SDL3, static | Covers XInput pads and DualSense/DS4 in one API |
| Target | win64 first, win32 before release | |
| Module role | Device I/O, haptic mixer, key and mouse injection | Mapping, menus and gameplay stay in Lua, where they reload without a restart |
| Without the module | The addon stays idle | The engine's own joystick support still works |

## Next

### Menus

- Spawn menu: recent, favorites, tools, per-item options (NPC weapon, prop skin, give or drop), browsing by game and addon. Search needs the on-screen keyboard.
- Pause menu through `OnPauseMenuShow`, shown only when opened from the pad. The main menu runs in the menu state, where addon Lua does not run.
- On-screen keyboard.
- Button glyphs for Xbox and PlayStation.

### Feedback

- Live haptics for weapon bases, instead of a fixed sound table:
  1. When a weapon is equipped, read its fire and reload sounds and filter them in the module in the background.
  2. Play them from the base's own shot and reload events.
  3. Add OGG and MP3 decoding to the module. TacRP, ArcCW and CW 2.0 are nearly all PCM WAV and can come first; Sandstorm is all OGG, M9K mostly MP3.
  4. Pick the low-pass and length from the sound, since hand tuning per weapon does not scale.
- Adaptive trigger profiles for weapon bases and the physgun.
- More events: gravity gun drop, footsteps, landing, damage.
- Lightbar, touchpad gestures, optional gyro aim.

### Aim assist

Runs clientside, limited by replicated server convars. Off by default on servers.

| Part | Behaviour |
|---|---|
| Slowdown | Lowers look speed while the reticle is near a target |
| Rotation | Adds part of the target's angular movement, only with stick input |
| ADS snap | Short pull when aiming starts, separate toggle |

- Server controls: master toggle, maximum strength per part, range, cone, target classes, team filter.
- Targets need line of sight and must not be noclipping, invisible or friendly.
- Active only while the pad is the current input device, and off while ARC9's or TacRP's own assist is on.
- The client enforces the limits, so a modified client can ignore them.

### Weapon bases

An adapter defines: match function, aim fraction, action map, trigger profile, shot and reload events.

Order: M9K, ARC9 (including a `sinput` shim), TacRP, ArcCW, MWB, Sandstorm, CW 2.0.

### Vehicles

Analog axes go to the server as unreliable net messages: 8 bit values, on change, at most about 30 per second. The server checks the driver and clamps values. Axes return to zero when messages stop.

1. Stock: usercmd only.
2. simfphys: `PressedKeys["joystick_*"]`.
3. Glide: `SetInputFloat`, with its mouse modes off while the pad is in use.
4. LVS: wheeldrive, then helicopter, fighterplane, starfighter, repulsorlift, powerboat, fakehover.

Feedback: brake resistance, engine vibration, gear shifts, wheel slip.

### Release

- win32 build, prebuilt modules, module version check.
- Workshop upload of the Lua part, with Advanced Toolgun [Hotbar] as a required item. Workshop addons cannot contain the module.

## Risks

| Risk | Mitigation |
|---|---|
| Mouse button injection needs window focus | Usercmd bits for weapons; `SendInput` only for addons that read button codes |
| Steam Input hides the DualSense | Detected, with a message in the settings |
| Addon updates break adapters | Each adapter checks that its functions exist and turns itself off if not |
| Servers without the addon | Not supported; client Lua does not run there |
