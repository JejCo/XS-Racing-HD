# Developer Console

## 1. Overview

The developer console is an in-game text console for debugging and tuning while the game is running. It lets you toggle debug views, change car handling values live, adjust time of day and weather, teleport, change game speed, and more, without editing scripts or restarting.

Key points:

- It is an **autoload** (global singleton) named `Console`, so it exists in every scene.
- It is **debug-build only**. In exported release builds it frees itself and does nothing.
- Systems register their own commands. The console itself contains engine, environment, weather, shader, and audio commands (`env_`, `sha_`, `aud_`). Car commands (`pla_`) live in the car controller, and AI commands (`ai_`) will live in the AI manager.

## 2. Quick Start

1. Run the game from the editor (or any debug build).
2. Press the **backtick key** (`` ` ``, top-left of the keyboard) to open the console.
3. Type `help` and press Enter.
4. Press the backtick key again (or **Esc**) to close it.

Examples:

```
env_draw_fps 1
env_draw_weather 1
env_time 22:30
env_weather storm 1
env_lightning 1.2
pla_draw_pos 1
env_timescale 0.3
pla_set rear_grip_multiplier 0.8
pla_tp 0 5 0
```

### Console controls

| Key | Action |
| --- | --- |
| `` ` `` (physical key) | Open or close the console. Works on any keyboard layout. |
| Enter | Run the command |
| Up / Down | Step through command history |
| Tab | Autocomplete a command name (lists the options if several match) |
| Esc | Close the console |

While the console is open, the mouse cursor is freed, and the car ignores driving input. The previous mouse mode is restored when it closes.

## 3. Command Syntax

```
command [argument] [argument] ...
```

- Arguments are separated by spaces. Quoted strings are **not** supported.
- Command names are case-insensitive. Property names used by `pla_set` and `pla_get` are case-sensitive.
- **Toggles** take `1`/`0` (also `on`/`off`, `true`/`false`, `yes`/`no`). Run a toggle **with no argument to flip it**, e.g. `env_draw_fps`.
- **Numeric commands** clamp the value to their allowed range. Running one with no argument prints its usage.
- `help` lists every registered command. `help <command>` shows one command's usage. `find <text>` searches names and descriptions.

## 4. Prefix Convention

Every command (except the general ones) starts with a prefix that tells you which system owns it.

| Prefix | System | Owned by |
| --- | --- | --- |
| *(none)* | General console utilities | `console.gd` |
| `sha_` | Shaders and rendering debug views | `console.gd` |
| `pla_` | Player / car | Car controller script |
| `env_` | Environment, time, weather, sky details, and engine | `console.gd` |
| `aud_` | Audio | `console.gd` |
| `ai_` | AI | AI manager script (not yet implemented) |

Use the full prefix. For example the position readout is `pla_draw_pos`, not `draw_pos`.

## 5. Command Reference

### 5.1 General

| Command | Description |
| --- | --- |
| `help [command]` | List all commands, or show usage for one |
| `find <text>` | Search command names and descriptions |
| `clear` | Clear the console output |
| `quit` | Exit the game |

### 5.2 Environment, Time, Weather & Sky (`env_`)

| Command | Arguments | Description |
| --- | --- | --- |
| `env_draw_fps` | `<0\|1>` | Show frames per second on screen |
| `env_draw_weather` | `<0\|1>` | Show FPS, clock time, weather preset, fog density, rain %, and snow % on screen |
| `env_draw_hitbox` | `<0\|1>` | Colored overlay for all collision shapes (see note below) |
| `env_timescale` | `<0-10>` | Game speed. `1` is normal, `0.3` is slow motion |
| `env_vsync` | `<0\|1>` | Toggle vertical sync |
| `env_maxfps` | `<0-1000>` | Frame cap. `0` is uncapped |
| `env_reload` | none | Reload the current scene (also unpauses the game) |
| `env_time` | `[0-24 \| HH:MM]` | Show the time of day, or set it. `0` is midnight, `6` is sunrise, `12` is noon, `18` is sunset. `6:30` also works |
| `env_daylength` | `<1-3600>` | Seconds for one full day/night cycle |
| `env_dayspeed` | `<-50-100>` | Day cycle speed multiplier (`1` is normal, negative runs backwards) |
| `env_nightspeed` | `<0.1-20>` | Extra speed multiplier while it is night |
| `env_daypause` | `<0\|1>` | Freeze or resume the time of day |
| `env_weather` | `[preset] [instant 0\|1]` | Show or set weather (`clear`, `partly_cloudy`, `fog`, `overcast`, `rain`, `snow`, `storm`) |
| `env_weather_cycle` | `<0\|1>` | Automatically cycle through weather presets |
| `env_snow` | `<0-1>` | Set live snowfall intensity |
| `env_fog` | `<0-0.1>` | Set live fog density |
| `env_lightning` | `[0.2-2.0]` | Trigger a lightning flash |
| `env_milkyway` | `<0-3>` | Adjust night-sky Milky Way band intensity |
| `env_cirrus` | `<0-1.5>` | Adjust daytime cirrus wisp strength |
| `env_contrails` | `<0-1.5>` | Adjust daytime contrail strength |
| `env_sunrays` | `<0-2>` | Adjust daytime radial sun ray strength |

The day/night commands control the node in the `day_night` group (the `DirectionalLight3D` running `day_night.gd`). The weather commands control the node in the `weather` group (`weather.gd`) and update the sky `ShaderMaterial` (`day_night.gdshader`). See section 8.1 and section 8.2. If a target node is not in its group, the command prints a warning or message and does nothing.

**Note on `env_draw_hitbox`:** Godot only draws collision shapes for nodes created *after* the setting changes. After toggling it, run `env_reload` so the current scene picks it up.

### 5.3 Shader / rendering (`sha_`)

These switch the viewport's built-in debug draw mode. Only one mode is active at a time, and turning one on replaces the previous one.

| Command | Arguments | Description |
| --- | --- | --- |
| `sha_wireframe` | `<0\|1>` | Wireframe rendering |
| `sha_unshaded` | `<0\|1>` | Flat colors, no lighting |
| `sha_overdraw` | `<0\|1>` | Overdraw visualization |
| `sha_normals` | `<0\|1>` | Normal buffer view |

**Known limitation:** wireframe may not render in some renderer configurations. The other views are more reliable.

Turning one view on resets the stored state of the other three, so running a toggle with no argument always flips the right way.

### 5.4 Audio (`aud_`)

| Command | Arguments | Description |
| --- | --- | --- |
| `aud_volume` | `<0-100>` | Master bus volume |
| `aud_music` | `<0-100>` | Volume of the bus named `Music` |
| `aud_sfx` | `<0-100>` | Volume of the bus named `SFX` |
| `aud_mute` | `<0\|1>` | Mute or unmute the master bus |

`aud_music` and `aud_sfx` require audio buses named exactly `Music` and `SFX` in the project's Audio Bus Layout. If a bus is missing, the command prints a message and does nothing.

### 5.5 Player / car (`pla_`)

These are registered by the car controller script (`VehicleBody3D`) when `register_console_commands` is enabled.

**On-screen readouts**

| Command | Arguments | Description |
| --- | --- | --- |
| `pla_draw_pos` | `<0\|1>` | Show car position on screen |
| `pla_draw_speed` | `<0\|1>` | Show speed, gear, RPM and boost on one line |
| `pla_draw_debug` | `<0\|1>` | Show or hide the car's full debug overlay |

**Movement**

| Command | Arguments | Description |
| --- | --- | --- |
| `pla_tp` | `<x> <y> <z>` | Teleport the car and zero its velocity |
| `pla_reset` | none | Keep position and heading, remove pitch and roll, lift 1 m, stop the car |

**Quick tuning**

| Command | Range | Sets |
| --- | --- | --- |
| `pla_speed` | 20-500 | `max_speed_kmh` |
| `pla_power` | 0.1-10 | `power_multiplier` |
| `pla_grip` | 0.5-50 | `friction_slip` |
| `pla_gravity` | 0-10 | `gravity_scale` (1 is normal) |
| `pla_mass` | 100-5000 | `mass_kg` |

**Drivetrain and gearbox**

| Command | Arguments | Description |
| --- | --- | --- |
| `pla_drivetrain` | `<rwd\|fwd\|awd>` | Change which wheels are driven |
| `pla_gear` | `<-1\|1..n>` | Force a gear (`-1` is reverse) |
| `pla_auto` | `<0\|1>` | Automatic or manual gearbox |
| `pla_tc` | `<0\|1>` | Traction control |

**Boost**

| Command | Arguments | Description |
| --- | --- | --- |
| `pla_boost_infinite` | `<0\|1>` | Boost never drains |
| `pla_boost_fill` | none | Refill the boost tank |

**Live tuning (works on any exported variable of the car script)**

| Command | Arguments | Description |
| --- | --- | --- |
| `pla_set` | `<property> <value>` | Set any exported property, then re-apply settings |
| `pla_get` | `<property>` | Print a property's current value |
| `pla_list` | none | List every tunable property |
| `pla_live_tuning` | `<0\|1>` | Re-apply all settings every frame |

`pla_set` supports floats, ints, bools and Vector3 values (three numbers). Examples:

```
pla_set rear_grip_multiplier 0.8
pla_set handbrake_rear_grip 0.2
pla_set automatic 0
pla_set center_of_mass_offset 0 -0.5 0
```

Property names match the exported variables in the car script, which are also the names shown in the Inspector. Names beginning with an underscore are private and cannot be accessed.

Values set through the console are **not saved**. When you find a setting you like, copy it into the Inspector or the script.

### 5.6 AI (`ai_`): planned

The AI commands are specified but not yet implemented. They should be registered by the AI manager script once it exists.

| Command | Arguments | Description |
| --- | --- | --- |
| `ai_stop` | `<0\|1>` | Pause AI movement |
| `ai_speed` | `<0-100>` | Change AI movement speed |

## 6. Architecture

```
Console (autoload, CanvasLayer, layer 100)
  |-- overlay Label        on-screen readouts (fps, weather, position, ...)
  |-- PanelContainer       the console window
        |-- RichTextLabel  output log
        |-- LineEdit       command input
```

- The console is a `CanvasLayer` with `process_mode = ALWAYS`, so it works while the game is paused.
- The UI is built in code. There is no scene file to maintain.
- Commands are stored in a dictionary: `name -> { callable, help }`.
- On-screen readouts are stored as *watches*: `name -> { getter, enabled }`. The overlay only processes each frame while at least one watch is enabled.
- Commands are looked up by lowercase name. If two scripts register the same name, **the last one wins**.
- If a command's owner node is freed, the console detects the invalid callable when it is next run, reports it, and removes the command.

## 7. Adding Your Own Commands

Register commands from the script that owns the relevant state, usually in `_ready()`. Autoloads load before scenes, so `Console` always exists by then.

Guard the registration so release builds don't touch a freed console:

```gdscript
func _ready() -> void:
    if OS.is_debug_build():
        _register_console_commands()
```

### 7.1 API reference

| Function | Use |
| --- | --- |
| `Console.register(name, callable, help)` | A raw command. The callable receives an `Array` of `String` arguments and may return a `String` to print. |
| `Console.register_toggle(name, setter, help)` | A `0/1` toggle. The setter receives a `bool`. With no argument the value flips. |
| `Console.register_number(name, setter, min, max, help)` | A clamped number. The setter receives a `float`. |
| `Console.register_watch(name, getter, help)` | A toggle that shows a live on-screen readout. The getter returns the text each frame. |
| `Console.execute(text)` | Run a command string from code, e.g. `Console.execute("env_timescale 0.5")`. |
| `Console.print_line(text)` | Print to the console. Supports BBCode. |
| `Console.print_warning(text)`, `Console.print_error(text)` | Print in yellow or red. |
| `Console.is_open` | `true` while the console is open. Use this to block gameplay input. |
| `Console.pause_on_open` | Set to `true` to pause the game while the console is open (default `false`). |
| `Console.command_executed` | Signal emitted after a command runs (command name, args). |

### 7.2 Examples

A toggle:

```gdscript
Console.register_toggle("ai_stop", func(on): ai_paused = on,
    "ai_stop <0|1> - pause AI movement")
```

A ranged number:

```gdscript
Console.register_number("ai_speed", func(v): ai_speed_multiplier = v / 100.0, 0, 100,
    "ai_speed <0-100> - AI speed")
```

An on-screen readout:

```gdscript
Console.register_watch("pla_draw_pos",
    func(): return "Pos: %s" % global_position,
    "pla_draw_pos <0|1> - show position")
```

A raw command with arguments:

```gdscript
Console.register("pla_tp", _cmd_tp, "pla_tp <x> <y> <z> - teleport")

func _cmd_tp(args: Array):
    if args.size() < 3:
        return "Usage: pla_tp <x> <y> <z>"
    global_position = Vector3(float(args[0]), float(args[1]), float(args[2]))
    return "Teleported"
```

### 7.3 Conventions

- **Use the right prefix** from section 4. Don't invent new prefixes without agreeing on them with the team.
- **Always write a help string.** Start it with the usage, e.g. `"pla_tp <x> <y> <z> - teleport"`. It is what `help` and `find` display.
- **Validate arguments** and return a `Usage: ...` string when they are wrong. Never let a bad argument crash the game.
- **Return a short confirmation** (e.g. `"ai_speed = 50"`) so the user can see the command worked.
- **Prefer named functions** for commands longer than a few lines instead of multi-line lambdas.
- **Debug only:** wrap registration in `if OS.is_debug_build()`.
- **Don't register the same command from several nodes.** If multiple instances of a scene exist (for example several cars), only one of them should register. See section 8.

## 8. Car Controller Integration

The car controller registers all `pla_` commands in `_register_console_commands()`, called from `_ready()`.

- **`register_console_commands` export:** enable this on the **player** car only. If AI cars use the same script and also register, they will overwrite the player's commands, because the last registration wins.
- **Input blocking:** `_read_input()` checks `Console.is_open` and zeroes throttle, brake, handbrake, steering and boost while the console is open. Without this, typing letters into the console would drive the car.
- **Applying changes:** commands that change values used by the suspension, mass or drivetrain call `apply_settings()` afterward. If you add a new command that changes such a value, do the same.
- **Debug overlay overlap:** the car's debug overlay fills the screen in two columns, and the console's readouts appear in the top-left. They overlap if both are on. Change `overlay.position` in `console.gd` if needed.

### 8.1 Day/night integration

The `env_time`, `env_daylength`, `env_dayspeed`, `env_nightspeed`, `env_daypause`, and sky detail commands (`env_cirrus`, `env_contrails`, `env_sunrays`) find the day/night node through the `day_night` group.

1. `day_night.gd` adds itself to the `"day_night"` group in `_ready()` (or you can tick the `day_night` group in the node's **Node > Groups** tab).
2. The node exposes `time_of_day` (0–24 hours, where `0` is midnight, `6` is sunrise, `12` is noon, and `18` is sunset), `day_length_seconds`, `time_scale`, `night_time_scale`, and `paused`, along with base sky detail values (`base_sun_rays`, `base_cirrus`, `base_contrails`).
3. When `world_environment` has a `Sky` using `day_night.gdshader`, `day_night.gd` also drives the sky shader parameters (`milky_way_tilt_deg`, `meteor_frequency`, `sun_rays`, `day_haze_strength`, `cirrus_strength`, and `contrail_strength`) and `weather_light_mult`.

### 8.2 Weather integration

The `env_weather`, `env_weather_cycle`, `env_snow`, `env_fog`, and `env_lightning` commands look for a node in the `"weather"` group running `weather.gd` (and read `env_milkyway` from the active sky `ShaderMaterial`).

1. `weather.gd` adds itself to the `"weather"` group in `_ready()` and auto-discovers `day_night` and `world_environment` if not assigned in the Inspector.
2. Presets include `clear`, `partly_cloudy`, `fog`, `overcast`, `rain`, `snow`, and `storm`, with smooth blending (`transition_duration`) and optional auto-cycling (`auto_cycle`).
3. When `snow_particles` or `rain_particles` are left unassigned in the Inspector, `weather.gd` creates camera-following `GPUParticles3D` emitters using `p.draw_pass_1 = mesh` and `BaseMaterial3D.BILLBOARD_ENABLED` for compatibility.

### 8.3 On-foot controller integration

If the player is a `CharacterBody3D` such as `on_foot.gd`, it needs the same input block as the car, or typing in the console moves the player and a click outside the panel re-captures the mouse.

Because the console frees itself in release builds, check the build type first:

```gdscript
func _console_open() -> bool:
    return OS.is_debug_build() and Console.is_open
```

Then use it at the top of the relevant functions:

```gdscript
func _physics_process(delta):
    var input_dir := Vector2.ZERO if _console_open() else Input.get_vector("left", "right", "up", "down").normalized()
    ...

func _unhandled_input(event):
    if _console_open():
        return
    ...
```

Also guard the `jump` and `sprint` checks the same way, or they will fire while you type a space or Shift.

## 9. Release Builds

In `_ready()`, the console calls `queue_free()` when `OS.is_debug_build()` is false. That means:

- Exported release builds contain no working console.
- The `Console` autoload name still exists in the project, but its node is freed. **Never call `Console` methods in code that can run in release builds** without first checking `OS.is_debug_build()`.
- To ship the console in a release build (for example a QA build), remove that check from `console.gd`.

## 10. Troubleshooting

| Problem | Likely cause and fix |
| --- | --- |
| Console doesn't open | Check `Console` is listed under Project Settings > Globals > Autoload with the exact name `Console`, and that you're running a debug build. |
| Typing `a`/`d` still steers the car | Step 3 of the car integration (the `Console.is_open` check in `_read_input()`) is missing. |
| `Unknown command` for a `pla_` command | The car script hasn't registered yet, or `register_console_commands` is off on that car. |
| A command does the wrong thing after adding a second car | Duplicate registration. The last car registered wins. Disable registration on non-player cars. |
| `env_draw_hitbox` shows nothing | Run `env_reload` afterward. Shapes created before the toggle are not drawn. |
| `sha_wireframe` shows nothing | Renderer-dependent. Try `sha_unshaded` or `sha_normals`. |
| `aud_music` / `aud_sfx` say the bus doesn't exist | Create audio buses named exactly `Music` and `SFX`. |
| `No day/night node found` | The light isn't in the `day_night` group. See section 8.1. |
| `No weather node found` | The weather node isn't in the `weather` group or `weather.gd` hasn't been added to the scene. See section 8.2. |
| Snow or rain particles error on setup | Ensure `p.draw_pass_1 = mesh` and `BaseMaterial3D.BILLBOARD_ENABLED` are used in `weather.gd`. |
| Typing moves the player, or clicking re-captures the mouse | The on-foot controller doesn't check `Console.is_open`. See section 8.3. |
| Mixed indentation error in the car script | Don't mix tabs and spaces. The car script uses 4 spaces; `console.gd` uses tabs. |
| `pla_set` says no property | Property names are case-sensitive and must be exported variables of the car script. Run `pla_list`. |
| Console used after being freed | You called `Console` in a release build. Guard with `OS.is_debug_build()`. |

## 11. Known Limitations

- Arguments cannot contain spaces or quotes.
- No persistent history between sessions.
- Values changed via the console are not saved.
- Only the first word of a command is autocompleted.
- The `ai_` commands are not implemented yet.

## 12. Checklist for Adding a New Command

1. Pick the correct prefix (section 4).
2. Register it from the owning script, inside `if OS.is_debug_build()`.
3. Write a help string that begins with the usage.
4. Validate arguments and return `Usage: ...` on bad input.
5. Return a short confirmation string.
6. If it changes car physics values, call `apply_settings()`.
7. If several instances of the node can exist, make sure only one registers.
8. If it controls an object found by group (like the day/night or weather node), handle the "not found" case and print a message.
9. Add it to the command reference in this document.
