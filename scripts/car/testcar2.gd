extends VehicleBody3D
## Advanced arcade/sim car controller for VehicleBody3D (Godot 4.x).
## Drop-in replacement for the old testcarctrl.gd: same exports, same public variables,
## same signals, same race-manager interface. Everything new is OFF or neutral by default,
## so your current tuning keeps working. Hover any property in the Inspector for its tooltip.
##
## SETUP
##   1. Attach this script to the VehicleBody3D that is the ROOT of your car scene.
##   2. Make the VehicleWheel3D nodes DIRECT children of it.
##   3. Tick "Use As Steering" on the front wheels (or leave Auto Detect Front Wheels on).
##   4. Optional: a Camera3D child is found automatically. Only the player's camera is used.
##   5. Missing Input Map actions are created automatically (see "Input Actions").
##
## WHAT'S IN HERE
##   Presets ............ Arcade / Simulation / Drift / Offroad / Truck in one click
##   Engine ............. torque curve (built-in or your own Curve), power, redline, top speed
##   Gearbox ............ automatic (with kickdown) or manual, working reverse
##   Steering ........... speed sensitive, input smoothing, countersteer assist, drift steer bonus
##   Assists ............ ABS, traction control, stability control, anti-roll, air control
##   Surfaces ........... grip and drag by physics-body group (grass, sand, ice...)
##   Tyres .............. optional wear that reduces grip
##   Drift .............. detection, signal, optional boost charging while drifting
##   Boost .............. nitro tank, pad boost, drift boost, pickups via add_boost()
##   Slipstream ......... drafting behind other racers
##   Recovery ........... reset key, flip recovery, kill plane, respawn points
##   Built-in AI ........ follows a Path3D (group "race_path") or Marker3Ds (group "ai_waypoint")
##   Camera ............. FOV by speed, boost kick, impact shake, optional chase camera
##   Audio / effects .... engine, skid, wind and boost audio, tyre smoke and boost particles
##   Debug .............. full or compact overlay
##
## QUICK TUNING GUIDE (what to change when the car feels wrong)
##   Too slow / weak ........ raise Engine > Power Multiplier or Peak Torque Nm
##   Top speed too low ...... raise Engine > Max Speed Kmh
##   Wheels spin on launch .. raise Grip > Friction Slip, or turn on Traction Control
##   Understeers (plows) .... raise Grip > Front Grip Multiplier
##   Too twitchy / spins .... lower Steering > Max Steer Angle High Speed, raise Chassis > Yaw Stability
##   Won't drift ............ lower Grip > Rear Grip Multiplier or Handbrake Rear Grip, or use the Drift preset
##   Rolls over easily ...... lower Chassis > Center Of Mass Offset (more negative Y), raise Chassis > Anti Roll
##   Bouncy suspension ...... raise Suspension > Damping Compression / Relaxation
##   Bottoms out ............ raise Suspension > Stiffness, or Suspension Travel
##   AI cars don't move ..... add a Path3D to group "race_path" (see Built-in AI)

signal gear_changed(new_gear: int)
signal boost_changed(amount: float, capacity: float)
## Emitted when the car starts or stops drifting.
signal drift_changed(drifting: bool)
## Emitted on a hard hit. impact_speed is the speed lost in m/s.
signal collided(impact_speed: float, other: Node)
## Emitted after the car was put back on the track (reset key, flip recovery, kill plane, stuck AI).
signal respawned

enum Drivetrain { RWD, FWD, AWD }
enum Preset { CUSTOM, ARCADE, SIMULATION, DRIFT, OFFROAD, TRUCK }
enum DebugMode { FULL, COMPACT }

const GRAVITY := 9.81
const RACER_GROUP := &"racer"
const PLAYER_GROUP := &"player"
const COMMAND_UID := "uid://c542bvjlmhcss"

# =========================================================
# PRESET
# =========================================================
@export_group("Preset")

## Applies a bundle of tuned values at start. CUSTOM leaves every value exactly as set in the Inspector.
## A preset overwrites many values below, so pick one and then fine tune with Live Tuning on.
@export var preset: Preset = Preset.CUSTOM
## ON = the preset is applied automatically when the car spawns. OFF = call apply_preset() yourself.
@export var apply_preset_on_ready := true

# =========================================================
# INPUT ACTIONS
# =========================================================
@export_group("Input Actions")

## Input Map action for the gas pedal.
@export var action_accelerate: StringName = &"Accelerate"
## Input Map action for the brake pedal (also reverses if Automatic Reverse is on).
@export var action_brake: StringName = &"Brake"
## Input Map action for the handbrake. Locks the rear wheels, used for drifting.
@export var action_handbrake: StringName = &"Handbrake"
## Input Map action to shift up (manual gearbox only).
@export var action_shift_up: StringName = &"ShiftUp"
## Input Map action to shift down (manual gearbox only).
@export var action_shift_down: StringName = &"ShiftDown"
## Input Map action for nitro/boost. Hold to use.
@export var action_boost: StringName = &"Boost"
## Input Map action for steering left.
@export var action_turn_left: StringName = &"TurnLeft"
## Input Map action for steering right.
@export var action_turn_right: StringName = &"TurnRight"
## Input Map action that puts the car back on the track (also fixes a flipped car).
@export var action_reset: StringName = &"Reset"
## Input Map action that toggles the headlights.
@export var action_headlights: StringName = &"Headlights"
## Optional: an Input Map action that shows/hides the debug overlay while playing. Leave empty to disable.
@export var action_toggle_debug: StringName = &""
## If the turn actions don't exist yet, create them automatically (A / D, arrows and left stick).
@export var auto_register_turn_actions := true
## If any other action above doesn't exist yet, create it with a default key or button.
## W/S or Up/Down = gas/brake, Space = handbrake, Shift = boost, E/Q = shift, R = reset, L = lights.
@export var auto_register_other_actions := true

# =========================================================
# INPUT FEEL
# =========================================================
@export_group("Input Feel")

## Seconds-based speed at which the gas input rises (units per second). 0 = instant. Smooths keyboard throttle.
@export_range(0.0, 20.0, 0.1) var throttle_rise := 0.0
## How fast the gas input falls when you let go. 0 = instant.
@export_range(0.0, 20.0, 0.1) var throttle_fall := 0.0
## How fast the brake input rises. 0 = instant.
@export_range(0.0, 20.0, 0.1) var brake_rise := 0.0
## How fast the brake input falls. 0 = instant.
@export_range(0.0, 20.0, 0.1) var brake_fall := 0.0
## How fast the steering input moves away from center (units per second). 0 = instant. About 4 feels good on keyboard.
@export_range(0.0, 20.0, 0.1) var steer_input_rise := 0.0
## How fast the steering input returns to center. 0 = instant.
@export_range(0.0, 20.0, 0.1) var steer_input_fall := 0.0
## Shapes analog steering. 1 = linear. Above 1 = finer control near the center (good for sticks).
@export_range(0.5, 3.0, 0.05) var steer_input_exponent := 1.0
## Ignore tiny stick movements below this amount (fixes controller drift).
@export_range(0.0, 0.5, 0.01) var steering_deadzone := 0.05

# =========================================================
# CHASSIS
# =========================================================
@export_group("Chassis")

## Weight of the car. Heavier cars accelerate slower and are harder to turn.
@export_range(100.0, 10000.0, 10.0, "or_greater", "suffix:kg") var mass_kg := 1000.0
## Moves the center of gravity relative to the body. Lower Y (e.g. -0.5) = more stable, harder to flip. Higher = tippy.
@export var center_of_mass_offset := Vector3(0.0, -0.3, 0.0)
## Air resistance on the whole body, slows the car at all times. Usually leave at 0 (use Aero > Drag Coefficient instead).
@export_range(0.0, 5.0, 0.01) var linear_damping := 0.0
## Resistance to spinning while the wheels touch the ground. Higher = the car resists rotating, feels heavier and calmer.
@export_range(0.0, 10.0, 0.05) var angular_damping_ground := 0.5
## Resistance to spinning while airborne. Higher = the car stops tumbling in the air sooner.
@export_range(0.0, 10.0, 0.05) var angular_damping_air := 2.0
## Gently fights unwanted spinning (yaw) on the ground. 0 = off (loose, arcade drifting). 1+ = very stable, "on rails".
@export_range(0.0, 3.0, 0.05) var yaw_stability := 0.0
## Resists body roll (leaning in corners) with a counter torque. 0 = off. Helps tall or narrow cars stay on four wheels.
@export_range(0.0, 3.0, 0.05) var anti_roll := 0.0
## Lets you steer and pitch the car while airborne. 0 = off. Steer = roll, gas = nose down, brake = nose up.
@export_range(0.0, 3.0, 0.05) var air_control := 0.0
## Optional node that is shown while braking and hidden otherwise (assign your brake light mesh).
@export var brake_lights: Node3D
## Optional node shown while reversing (white reverse lights).
@export var reverse_lights: Node3D
## Optional node (mesh or Light3D) toggled by the Headlights action.
@export var headlights: Node3D
## Headlights state at spawn.
@export var headlights_on_at_start := false

# =========================================================
# ENGINE
# =========================================================
@export_group("Engine")

## Which wheels receive power. RWD = rear (drifty), FWD = front (stable), AWD = all four (grippy).
@export var drivetrain: Drivetrain = Drivetrain.RWD
## Strongest twist the engine produces (at Peak Torque RPM). The main "how strong is the engine" number.
@export_range(10.0, 3000.0, 5.0, "or_greater", "suffix:Nm") var peak_torque_nm := 250.0
## Engine speed when the car is stopped.
@export_range(500.0, 2000.0, 50.0, "suffix:rpm") var idle_rpm := 900.0
## Engine speed where the engine is strongest.
@export_range(1000.0, 12000.0, 50.0, "suffix:rpm") var peak_torque_rpm := 4500.0
## Redline. The engine produces no power at this speed.
@export_range(2000.0, 15000.0, 50.0, "suffix:rpm") var max_rpm := 7000.0
## Power at idle compared to peak (0 to 1). Higher = strong pull from a standstill.
@export_range(0.0, 1.0, 0.01) var low_end_torque := 0.55
## Power at redline compared to peak (0 to 1). Higher = keeps pulling hard at high RPM.
@export_range(0.0, 1.0, 0.01) var high_end_torque := 0.6
## Optional custom power curve. X = engine speed from idle (0) to redline (1), Y = power from 0 to 1.
## Leave empty to use the Low End / High End values above.
@export var torque_curve: Curve
## Fraction of engine power that reaches the wheels (0 to 1). Lower = weaker car.
@export_range(0.1, 1.0, 0.01) var drivetrain_efficiency := 0.85
## Simple strength knob. 1 = normal, 2 = twice the force. Easiest way to make the car faster or slower.
@export_range(0.1, 10.0, 0.05, "or_greater") var power_multiplier := 1.0
## Speed limit going forward. The engine stops pushing above this.
@export_range(20.0, 600.0, 1.0, "or_greater", "suffix:km/h") var max_speed_kmh := 220.0
## Speed limit in reverse.
@export_range(5.0, 200.0, 1.0, "suffix:km/h") var reverse_max_speed_kmh := 50.0
## How quickly the RPM needle follows the wheels. Higher = snappier, lower = lazier.
@export_range(1.0, 50.0, 0.5) var rpm_smoothing := 12.0
## Slowing effect when you lift off the gas. Higher = the car slows down faster when coasting.
@export_range(0.0, 30.0, 0.1) var engine_brake_force := 3.0

# =========================================================
# GEARBOX
# =========================================================
@export_group("Gearbox")

## ON = shifts gears for you. OFF = you shift with the Shift Up / Shift Down actions. AI cars always use automatic.
@export var automatic := true
## ON = manual shifting steps through Neutral (0) between Reverse (-1) and 1st (1). OFF = shifts straight between -1 and 1.
@export var manual_neutral_gear := true
## ON = pressing Brake while stopped switches to reverse by itself, and Brake then drives you backwards (automatic only).
@export var automatic_reverse := true
## One number per gear, 1st gear first. Big number = strong acceleration but low top speed. Add or remove entries to change the gear count.
@export var gear_ratios: Array[float] = [3.4, 2.3, 1.65, 1.25, 1.0, 0.82]
## Ratio used for reverse gear.
@export_range(0.5, 10.0, 0.05) var reverse_ratio := 3.2
## Extra multiplier applied to every gear. Higher = stronger acceleration, but the engine hits redline sooner.
@export_range(0.5, 10.0, 0.05) var final_drive := 3.5
## Time the engine cuts power during a gear change.
@export_range(0.0, 1.0, 0.01, "suffix:s") var shift_time := 0.2
## Automatic gearbox shifts UP when the engine passes this speed.
@export_range(1000.0, 15000.0, 50.0, "suffix:rpm") var auto_upshift_rpm := 6200.0
## Automatic gearbox shifts DOWN when the engine drops below this speed.
@export_range(500.0, 10000.0, 50.0, "suffix:rpm") var auto_downshift_rpm := 2800.0
## ON = flooring the gas makes the automatic drop a gear for more acceleration.
@export var kickdown_enabled := false
## Gas amount (0 to 1) that triggers a kickdown.
@export_range(0.5, 1.0, 0.01) var kickdown_throttle := 0.92
## Minimum time between two automatic shifts. Stops the box from hunting up and down.
@export_range(0.0, 2.0, 0.05, "suffix:s") var min_time_between_shifts := 0.4
## Optional command resource (uid://c542bvjlmhcss) or node tied into gearbox/shift events.
@export var gear_command: Resource
## Method name invoked on gear_command (or a fallback Node in group "gear_command") when shifting or executing commands.
@export var gear_command_method: StringName = &"execute"

# =========================================================
# STEERING
# =========================================================
@export_group("Steering")

## Maximum wheel turn angle when slow or stopped.
@export_range(1.0, 60.0, 0.5, "suffix:°") var max_steer_angle_low_speed := 32.0
## Maximum wheel turn angle at high speed. Keep this small so the car doesn't spin out.
@export_range(1.0, 60.0, 0.5, "suffix:°") var max_steer_angle_high_speed := 8.0
## Speed at which steering has fully reduced to the high-speed angle.
@export_range(10.0, 400.0, 1.0, "suffix:km/h") var steer_reduce_speed_kmh := 160.0
## Shape of the reduction. 1 = even. Below 1 = steering shrinks early. Above 1 = stays wide, then shrinks late.
@export_range(0.2, 3.0, 0.05) var steer_curve := 1.0
## How fast the wheels turn toward your input (radians per second). Higher = sharper response.
@export_range(0.1, 20.0, 0.1) var steer_speed := 3.0
## How fast the wheels return to center when you let go.
@export_range(0.1, 20.0, 0.1) var steer_return_speed := 5.0
## Auto-steers along a slide to help you catch drifts. 0 = off, 1 = strong help.
@export_range(0.0, 2.0, 0.05) var countersteer_assist := 0.0
## Extra steering angle allowed while drifting or using the handbrake. Makes big slides easier to hold.
@export_range(0.0, 30.0, 0.5, "suffix:°") var drift_steer_bonus_deg := 0.0

# =========================================================
# BRAKES
# =========================================================
@export_group("Brakes")

## Strength of the main brake.
@export_range(0.0, 200.0, 0.5) var brake_force := 40.0
## How much braking goes to the front wheels. 0.5 = even, 0.6 = more front (stable), lower = more rear (can spin).
@export_range(0.0, 1.0, 0.01) var brake_bias := 0.6
## Strength of the handbrake (acts on the rear wheels only).
@export_range(0.0, 200.0, 0.5) var handbrake_force := 60.0
## ABS. Releases the brake on any wheel that locks up, so you keep steering while braking hard.
@export var abs_enabled := false
## Grip level (0 to 1) below which ABS releases a wheel. Higher = it intervenes earlier.
@export_range(0.0, 1.0, 0.01) var abs_threshold := 0.75
## How much brake is kept on a wheel while ABS is releasing it. 0 = fully released.
@export_range(0.0, 1.0, 0.01) var abs_release := 0.3

# =========================================================
# GRIP AND DRIFTING
# =========================================================
@export_group("Grip and Drifting")

## Base tyre grip for every wheel. Higher = sticks to the road, lower = slides on ice.
@export_range(0.5, 50.0, 0.1) var friction_slip := 10.5
## Multiplier on all tyres at once. Use it for weather: 0.8 = wet road. Can be changed at runtime.
@export_range(0.1, 2.0, 0.01) var global_grip_multiplier := 1.0
## Multiplier on front tyre grip. Raise to fix understeer (car won't turn in).
@export_range(0.1, 3.0, 0.01) var front_grip_multiplier := 1.0
## Multiplier on rear tyre grip. Lower for easier drifting, raise for a planted rear.
@export_range(0.1, 3.0, 0.01) var rear_grip_multiplier := 1.0
## Rear grip left while the handbrake is held (0 = no grip, 1 = no change). Lower = easier to kick the rear out.
@export_range(0.0, 1.0, 0.01) var handbrake_rear_grip := 0.35
## How quickly rear grip drops/returns when pulling or releasing the handbrake.
@export_range(0.5, 30.0, 0.5) var handbrake_grip_response := 8.0
## Rear grip lost when you press the gas (0 to 0.8). Higher = power oversteer, the rear slides when accelerating.
@export_range(0.0, 0.8, 0.01) var power_oversteer := 0.1
## Reduces power when the driven wheels spin, helping you accelerate cleanly.
@export var traction_control := true
## Grip level below which traction control kicks in. Higher = it intervenes earlier.
@export_range(0.0, 1.0, 0.01) var traction_control_threshold := 0.6
## How much power traction control removes when active. 1 = cuts almost all power.
@export_range(0.0, 1.0, 0.01) var traction_control_strength := 0.7
## Stability control. Pushes the nose back toward the direction of travel when the car slides sideways. 0 = off.
@export_range(0.0, 3.0, 0.05) var stability_control := 0.0
## Slide angle (degrees) at which the car counts as drifting.
@export_range(3.0, 60.0, 0.5, "suffix:°") var drift_angle_threshold := 12.0
## Slowest speed at which a drift is detected.
@export_range(10.0, 120.0, 1.0, "suffix:km/h") var drift_min_speed_kmh := 30.0
## ON = drifting slowly refills the boost tank.
@export var drift_charges_boost := false
## Boost units gained per second at a 30 degree slide.
@export_range(0.0, 100.0, 0.5) var drift_boost_gain_per_sec := 12.0

# =========================================================
# SURFACES AND TYRES
# =========================================================
@export_group("Surfaces and Tyres")

## Grip multiplier per surface. The key is a GROUP name. Put your grass collider (StaticBody3D) in group "grass" and this takes effect.
@export var surface_grip: Dictionary = {"grass": 0.55, "sand": 0.45, "gravel": 0.75, "mud": 0.4, "ice": 0.2, "wet": 0.8}
## Extra rolling resistance per surface (same group names). Higher = slows the car down more.
@export var surface_drag: Dictionary = {"grass": 0.06, "sand": 0.15, "gravel": 0.03, "mud": 0.18}
## Constant rolling resistance on every surface. 0 = none. 0.015 is a normal road car.
@export_range(0.0, 0.3, 0.001) var rolling_resistance := 0.0
## ON = tyres wear out with sliding and lose grip over time.
@export var tyre_wear_enabled := false
## Wear per second at full sliding. 0.01 = a pair of tyres lasts about 100 seconds of constant drifting.
@export_range(0.0, 0.2, 0.001) var tyre_wear_rate := 0.004
## Grip lost when the tyres are completely worn (0 to 1).
@export_range(0.0, 0.9, 0.01) var tyre_wear_grip_loss := 0.4

# =========================================================
# SUSPENSION
# =========================================================
@export_group("Suspension")

## Length of the spring when the car is at rest (height of the car above the ground).
@export_range(0.01, 1.0, 0.01, "suffix:m") var rest_length := 0.15
## How far the wheel can move up and down from rest.
@export_range(0.01, 1.0, 0.01, "suffix:m") var suspension_travel := 0.2
## Front spring strength. Higher = stiffer, less body dive and roll.
@export_range(1.0, 200.0, 0.5) var stiffness_front := 45.0
## Rear spring strength. Higher = stiffer.
@export_range(1.0, 200.0, 0.5) var stiffness_rear := 45.0
## Maximum push each spring can deliver. Raise if the car sits too low or bottoms out when heavy.
@export_range(100.0, 50000.0, 50.0, "or_greater") var suspension_max_force := 6000.0
## Damping while the spring compresses (hitting a bump). Higher = firmer, less bouncy.
@export_range(0.0, 2.0, 0.01) var damping_compression := 0.83
## Damping while the spring extends (after a bump). Higher = settles faster.
@export_range(0.0, 2.0, 0.01) var damping_relaxation := 0.88
## How much the front tyres resist body roll in corners. Lower = more stable, higher = leans more.
@export_range(0.0, 1.0, 0.01) var roll_influence_front := 0.1
## How much the rear tyres resist body roll in corners. Lower = more stable, higher = leans more.
@export_range(0.0, 1.0, 0.01) var roll_influence_rear := 0.1
## If no wheel is marked "Use As Steering", the two front wheels (the ones further along +Z) are marked for you.
@export var auto_detect_front_wheels := true

# =========================================================
# AERO
# =========================================================
@export_group("Aero")

## Air resistance. Higher = lower top speed and more slowing when coasting.
@export_range(0.0, 3.0, 0.01) var drag_coefficient := 0.35
## Pushes the car into the road as it goes faster. Higher = more grip at speed.
@export_range(0.0, 5.0, 0.01) var downforce_coefficient := 0.8
## ON = driving close behind another racer reduces your drag and adds a little top speed.
@export var slipstream_enabled := false
## How far behind another car the draft works.
@export_range(5.0, 80.0, 1.0, "suffix:m") var slipstream_range := 30.0
## How wide the draft is at the rear of the car in front.
@export_range(0.5, 6.0, 0.1, "suffix:m") var slipstream_width := 2.2
## Drag removed at full draft (0 to 1).
@export_range(0.0, 1.0, 0.01) var slipstream_drag_reduction := 0.5
## Extra top speed at full draft.
@export_range(0.0, 60.0, 0.5, "suffix:km/h") var slipstream_speed_bonus_kmh := 12.0

# =========================================================
# BOOST
# =========================================================
@export_group("Boost")

## Turn the boost/nitro system on or off.
@export var boost_enabled := true
## Size of the boost tank.
@export_range(1.0, 1000.0, 1.0, "or_greater") var boost_capacity := 100.0
## How fast the tank empties while boosting (units per second).
@export_range(0.0, 500.0, 0.5) var boost_drain_per_sec := 30.0
## How fast the tank refills when not boosting (units per second).
@export_range(0.0, 500.0, 0.5) var boost_regen_per_sec := 10.0
## Wait after boosting before the tank starts refilling.
@export_range(0.0, 10.0, 0.1, "suffix:s") var boost_regen_delay := 1.5
## Minimum fuel needed to start a boost (stops rapid on/off spamming).
@export_range(0.0, 100.0, 1.0) var boost_min_to_start := 15.0
## Engine force multiplier while boosting. 1.6 = 60 percent more power.
@export_range(1.0, 5.0, 0.05) var boost_power_multiplier := 1.6
## Extra forward shove added on top of engine power while boosting.
@export_range(0.0, 20000.0, 50.0, "or_greater") var boost_extra_force := 3000.0
## Extra top speed allowed while boosting.
@export_range(0.0, 200.0, 1.0, "suffix:km/h") var boost_speed_bonus_kmh := 40.0

# =========================================================
# RECOVERY
# =========================================================
@export_group("Recovery")

## ON = a car that stays upside down or on its side is put back on the track. AI cars always do this.
@export var auto_respawn_when_flipped := true
## How upright the car must be to count as flipped. 1 = perfectly upright, 0 = on its side, -1 = upside down.
@export_range(-1.0, 0.9, 0.05) var flip_upright_threshold := 0.25
## Seconds the car must stay flipped and nearly still before it is respawned.
@export_range(0.5, 20.0, 0.5, "suffix:s") var flip_respawn_time := 3.0
## ON = respawn when the car falls below the Kill Plane height.
@export var kill_plane_enabled := true
## Height (world Y) below which the car counts as fallen off the map.
@export var kill_plane_y := -50.0
## How high above the track the car is placed when respawned, so the wheels don't clip into the road.
@export_range(0.0, 5.0, 0.05, "suffix:m") var respawn_height := 1.0

# =========================================================
# COLLISIONS
# =========================================================
@export_group("Collisions")

## ON = the car reports hits (collided signal) and shakes the camera. Needed for camera shake.
@export var collision_detection := true
## Speed lost in one hit (m/s) below which nothing happens.
@export_range(0.5, 30.0, 0.5, "suffix:m/s") var min_impact_speed := 4.0

# =========================================================
# BUILT-IN AI
# =========================================================
@export_group("Built-in AI")

## ON = cars that are not the player drive themselves along the track line. OFF = write ai_throttle / ai_brake / ai_steer from your own script.
@export var ai_builtin := true
## The track line the AI follows. Leave empty to use the first Path3D in group "race_path".
## If there is none, Marker3D nodes in group "ai_waypoint" are used in name order (Wp1, Wp2, ...).
@export var ai_path: Path3D
## ON = the line is a closed loop (circuit). OFF = point to point.
@export var ai_loop := true
## Distance between points sampled from the Path3D.
@export_range(0.5, 10.0, 0.5, "suffix:m") var track_line_spacing := 2.0
## Base driver skill. 1 = pushes hard and brakes late, lower = slower, earlier braking, more wobble.
@export_range(0.1, 1.0, 0.01) var ai_skill := 0.85
## Random skill change per car, so the field spreads out.
@export_range(0.0, 0.5, 0.01) var ai_skill_variation := 0.08
## Cornering speed guide in g. Higher = faster through corners. Lower it if AI cars slide off.
@export_range(0.2, 3.0, 0.05) var ai_cornering_grip_g := 1.0
## Braking strength the AI plans with. Higher = brakes later.
@export_range(2.0, 40.0, 0.5, "suffix:m/s²") var ai_brake_decel := 14.0
## Aim point distance at standstill.
@export_range(2.0, 40.0, 0.5, "suffix:m") var ai_lookahead_min := 8.0
## Extra aim point distance per second of speed. Higher = smoother, but cuts corners.
@export_range(0.0, 2.0, 0.05, "suffix:s") var ai_lookahead_time := 0.35
## Multiplies the steering the AI applies. Lower if AI cars zig-zag.
@export_range(0.2, 3.0, 0.05) var ai_steer_gain := 1.0
## Cars spread out sideways by up to this distance from the center line.
@export_range(0.0, 10.0, 0.1, "suffix:m") var ai_lane_spread := 1.5
## Sideways speed when changing lane.
@export_range(0.1, 10.0, 0.1, "suffix:m/s") var ai_lane_change_speed := 1.5
## ON = steer around cars that are ahead and slower.
@export var ai_avoid_cars := true
## How far ahead the AI looks for other cars.
@export_range(2.0, 60.0, 0.5, "suffix:m") var ai_avoid_distance := 14.0
## How much sideways room the AI takes to pass.
@export_range(0.5, 8.0, 0.1, "suffix:m") var ai_avoid_amount := 2.5
## Random reaction time before the AI leaves the grid (minimum).
@export_range(0.0, 2.0, 0.01, "suffix:s") var ai_reaction_min := 0.05
## Random reaction time before the AI leaves the grid (maximum).
@export_range(0.0, 2.0, 0.01, "suffix:s") var ai_reaction_max := 0.4
## ON = AI uses its boost on straights.
@export var ai_use_boost := true
## Rubber banding. AI speeds up when the player is far ahead and eases off when far behind. 0 = off, 0.1 = plus or minus 10 percent.
@export_range(0.0, 0.5, 0.01) var ai_rubber_band := 0.0
## Distance gap at which rubber banding reaches full strength.
@export_range(10.0, 400.0, 5.0, "suffix:m") var ai_rubber_band_distance := 120.0
## Seconds nearly stationary (while it should be moving) before an AI car is put back on the line.
@export_range(1.0, 15.0, 0.5, "suffix:s") var ai_stuck_time := 3.0

# =========================================================
# CAMERA
# =========================================================
@export_group("Camera")

## The camera that follows this car. Leave empty to use the first Camera3D child.
@export var camera: Camera3D
## ON = only the player's camera is active. Other cars' cameras are not used.
@export var camera_manage_current := true
## ON = cameras on AI cars are deleted at start (saves a little performance and avoids camera mix-ups).
@export var remove_camera_on_ai := true
## ON = the field of view widens with speed.
@export var camera_speed_fov := true
## Extra field of view (degrees) at top speed.
@export_range(0.0, 40.0, 0.5, "suffix:°") var camera_fov_speed_gain := 14.0
## Extra field of view (degrees) while boosting.
@export_range(0.0, 40.0, 0.5, "suffix:°") var camera_fov_boost_kick := 8.0
## How quickly the field of view changes.
@export_range(0.5, 20.0, 0.5) var camera_fov_smoothing := 4.0
## Camera shake after a hit. Needs Collisions > Collision Detection. 0 = off.
@export_range(0.0, 3.0, 0.05) var camera_shake_on_impact := 1.0
## Camera shake at speed (wind / rumble). 0 = off.
@export_range(0.0, 1.0, 0.01) var camera_speed_shake := 0.0
## ON = this script moves the camera behind the car with smoothing. OFF = the camera stays where you placed it (rigid).
@export var camera_chase := false
## Where the chase camera sits, relative to the car's heading. +Z is forward, so a negative Z is behind.
@export var camera_chase_offset := Vector3(0.0, 2.2, -5.5)
## Height above the car that the chase camera looks at.
@export_range(0.0, 4.0, 0.05, "suffix:m") var camera_look_height := 1.0
## How far in front of the car the chase camera looks.
@export_range(0.0, 20.0, 0.5, "suffix:m") var camera_look_ahead := 4.0
## How tightly the chase camera follows in position. Lower = lazier.
@export_range(0.5, 30.0, 0.5) var camera_follow_speed := 8.0
## How tightly the chase camera turns with the car. Lower = lazier, swings out in corners.
@export_range(0.5, 30.0, 0.5) var camera_turn_speed := 3.5
## How much the chase camera follows the direction of travel instead of the car's nose (0 to 1). Higher = looks along drifts.
@export_range(0.0, 1.0, 0.01) var camera_velocity_blend := 0.5

# =========================================================
# AUDIO AND EFFECTS
# =========================================================
@export_group("Audio and Effects")

## Looping engine sound. Pitch follows RPM, volume follows the gas.
@export var engine_audio: AudioStreamPlayer3D
## Looping tyre screech. Volume follows how much the tyres slide.
@export var skid_audio: AudioStreamPlayer3D
## Looping wind noise. Volume follows speed.
@export var wind_audio: AudioStreamPlayer3D
## One-shot sound played when a boost starts.
@export var boost_audio: AudioStreamPlayer3D
## Engine pitch at idle.
@export_range(0.1, 3.0, 0.05) var engine_pitch_idle := 0.6
## Engine pitch at redline.
@export_range(0.1, 5.0, 0.05) var engine_pitch_max := 2.2
## Engine volume (dB) when the gas is released.
@export_range(-60.0, 6.0, 0.5, "suffix:dB") var engine_volume_idle_db := -9.0
## Engine volume (dB) at full gas.
@export_range(-60.0, 6.0, 0.5, "suffix:dB") var engine_volume_full_db := 0.0
## Speed at which the wind sound is at full volume.
@export_range(20.0, 400.0, 5.0, "suffix:km/h") var wind_full_speed_kmh := 200.0
## Particles that appear while tyres slide. If you give one per wheel (same order as the wheels), each follows its own wheel.
@export var tyre_smoke: Array[Node3D] = []
## How much a tyre must slide (0 to 1) before smoke appears.
@export_range(0.05, 1.0, 0.01) var smoke_slip_threshold := 0.3
## Particles (flames, trails) that are on while boosting.
@export var boost_particles: Array[Node3D] = []

# =========================================================
# TUNING / DEBUG
# =========================================================
@export_group("Tuning and Debug")

## ON = re-applies all Chassis, Engine and Suspension values every frame. Turn on, run the game, and edit values in the Remote tab of the Scene dock to tune live. Turn off for release.
@export var live_tuning := false
## Master switch for all debug output.
@export var debug_enabled := true
## Show the debug text overlay on screen.
@export var debug_on_screen := true
## FULL = the big two-column overlay. COMPACT = one small line.
@export var debug_mode: DebugMode = DebugMode.FULL
## Show the per-wheel list in the FULL overlay.
@export var debug_show_wheels := true
## Also print the debug text to the Output panel (can be very spammy).
@export var debug_in_console := false
## Seconds between debug updates.
@export_range(0.05, 5.0, 0.05, "suffix:s") var debug_interval := 0.5
## Text size of the on-screen debug overlay.
@export_range(8, 48, 1) var debug_font_size := 13

# =========================================================
# PUBLIC STATE (read these from your HUD scripts)
# =========================================================
var gear := 1
var rpm := 0.0
var speed_ms := 0.0
var speed_kmh := 0.0
var forward_speed := 0.0
var boost_amount := 0.0
var is_boosting := false
## Slide angle in degrees (0 = driving straight).
var drift_angle_deg := 0.0
var is_drifting := false
## Seconds the current drift has lasted.
var drift_time := 0.0
## 0 = new tyres, 1 = worn out (only changes with Tyre Wear on).
var tyre_wear := 0.0
var grounded_wheels := 0
var is_grounded := false
## Distance driven along the track line in metres, including laps. Higher = further ahead. Needs a track line (see Built-in AI).
var race_progress := 0.0
var lights_on := false
var _pad_time := 0.0
var _pad_accel := 0.0
var _pad_speed_bonus := 0.0

# --- Race interface (set by race_manager.gd) ---
var is_player := true      # true keeps a lone test car drivable
var grid_position := 0
var can_race := true
## ON = the built-in AI drives this car even if it is the player (e.g. cruise after the finish).
var autopilot := false
# An AI driver writes to these. Steering: positive = left (same as the Turn actions).
var ai_throttle := 0.0
var ai_brake := 0.0
var ai_steer := 0.0

# =========================================================
# INTERNAL STATE
# =========================================================
var _wheels: Array[VehicleWheel3D] = []
var _front: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _traction: Array[VehicleWheel3D] = []
var _wheelbase := 2.6

var _throttle := 0.0
var _brake_in := 0.0
var _handbrake := 0.0
var _steer_input := 0.0
var _boost_held := false

var _drive := 0.0
var _brake_cmd := 0.0
var _steer := 0.0
var _hb_factor := 0.0
var _shift_timer := 0.0
var _since_shift := 99.0
var _boost_regen_timer := 0.0
var _avg_skid := 1.0
var _slip_amount := 0.0
var _surface_mult: Array[float] = []
var _surface_drag := 0.0
var _slipstream := 0.0
var _flip_timer := 0.0

var _prev_velocity := Vector3.ZERO
var _tp_pending := false
var _tp_transform := Transform3D.IDENTITY
var _has_respawn_point := false
var _respawn_transform := Transform3D.IDENTITY

# Track line (shared by AI, progress and respawn)
var _line_pts := PackedVector3Array()
var _line_cum := PackedFloat32Array()
var _line_len := 0.0
var _line_closed := true
var _line_idx := 0
var _line_valid := false
var _line_laps := 0

# AI
var _ai_skill_eff := 0.85
var _ai_lane := 0.0
var _ai_lane_base := 0.0
var _ai_noise_phase := 0.0
var _ai_reaction_left := 0.0
var _ai_boost := false
var _ai_stuck := 0.0
var _ai_target_speed := 0.0
var _ai_warned := false

# Camera
var _cam_base_fov := 75.0
var _cam_pos := Vector3.ZERO
var _cam_yaw := 0.0
var _shake := 0.0
var _boost_audio_was_on := false
var _was_drifting := false

# Debug
var _debug_timer := 0.0
var _debug_canvas: CanvasLayer
var _debug_label_left: Label
var _debug_label_right: Label


func _ready() -> void:
    if preset != Preset.CUSTOM and apply_preset_on_ready:
        apply_preset(preset)

    _register_default_actions()
    _resolve_gear_command_uid()

    _collect_wheels()
    apply_settings()

    boost_amount = boost_capacity
    steering = 0.0
    lights_on = headlights_on_at_start
    _apply_headlights()

    add_to_group(RACER_GROUP)

    if collision_detection:
        contact_monitor = true
        max_contacts_reported = maxi(max_contacts_reported, 8)
        body_entered.connect(_on_body_entered)

    _ai_skill_eff = clampf(ai_skill + randf_range(-ai_skill_variation, ai_skill_variation), 0.1, 1.0)
    _ai_lane_base = randf_range(-ai_lane_spread, ai_lane_spread)
    _ai_lane = _ai_lane_base
    _ai_noise_phase = randf() * TAU

    _build_track_line()
    _setup_camera()
    _create_debug_overlay()


## Pushes the exported values onto the body and wheels. Called automatically at start
## (and every frame if Live Tuning is on). Call it yourself after changing values in code.
func apply_settings() -> void:
    mass = mass_kg
    center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
    center_of_mass = center_of_mass_offset
    linear_damp = linear_damping

    _traction.clear()

    for w in _wheels:
        var is_front := _front.has(w)

        w.wheel_rest_length = rest_length
        w.suspension_travel = suspension_travel
        w.suspension_stiffness = stiffness_front if is_front else stiffness_rear
        w.suspension_max_force = suspension_max_force
        w.damping_compression = damping_compression
        w.damping_relaxation = damping_relaxation
        w.wheel_roll_influence = -roll_influence_front if is_front else -roll_influence_rear

        match drivetrain:
            Drivetrain.RWD:
                w.use_as_traction = not is_front
            Drivetrain.FWD:
                w.use_as_traction = is_front
            Drivetrain.AWD:
                w.use_as_traction = true

        if w.use_as_traction:
            _traction.append(w)


## Applies a bundle of tuned values. Overwrites many exported values. Call apply_settings() afterwards if the car is already running.
func apply_preset(p: Preset) -> void:
    match p:
        Preset.ARCADE:
            drivetrain = Drivetrain.AWD
            friction_slip = 12.0
            power_oversteer = 0.05
            traction_control = true
            traction_control_strength = 0.6
            stability_control = 0.5
            countersteer_assist = 0.4
            yaw_stability = 0.6
            anti_roll = 0.8
            angular_damping_ground = 1.0
            max_steer_angle_high_speed = 11.0
            steer_speed = 4.5
            steer_return_speed = 7.0
            steer_input_rise = 5.0
            steer_input_fall = 7.0
            downforce_coefficient = 1.2
            abs_enabled = true
            automatic = true
            automatic_reverse = true
            kickdown_enabled = true
            drift_charges_boost = true
            drift_steer_bonus_deg = 6.0

        Preset.SIMULATION:
            drivetrain = Drivetrain.RWD
            friction_slip = 9.5
            power_oversteer = 0.2
            traction_control = false
            stability_control = 0.0
            countersteer_assist = 0.0
            yaw_stability = 0.0
            anti_roll = 0.2
            angular_damping_ground = 0.4
            max_steer_angle_high_speed = 5.0
            steer_speed = 2.2
            steer_return_speed = 3.5
            steer_input_rise = 3.0
            steer_input_fall = 4.0
            downforce_coefficient = 1.0
            abs_enabled = false
            tyre_wear_enabled = true
            rolling_resistance = 0.015
            slipstream_enabled = true
            drift_charges_boost = false
            drift_steer_bonus_deg = 0.0

        Preset.DRIFT:
            drivetrain = Drivetrain.RWD
            power_multiplier = 1.3
            friction_slip = 10.0
            rear_grip_multiplier = 0.75
            handbrake_rear_grip = 0.2
            power_oversteer = 0.35
            traction_control = false
            stability_control = 0.2
            countersteer_assist = 0.8
            yaw_stability = 0.2
            max_steer_angle_high_speed = 14.0
            steer_speed = 5.0
            steer_return_speed = 8.0
            drift_steer_bonus_deg = 10.0
            drift_angle_threshold = 10.0
            drift_charges_boost = true
            abs_enabled = false

        Preset.OFFROAD:
            drivetrain = Drivetrain.AWD
            rest_length = 0.25
            suspension_travel = 0.3
            stiffness_front = 30.0
            stiffness_rear = 30.0
            damping_compression = 0.7
            damping_relaxation = 0.8
            friction_slip = 8.0
            downforce_coefficient = 0.4
            max_steer_angle_high_speed = 14.0
            steer_speed = 3.5
            traction_control = true
            anti_roll = 1.0
            air_control = 0.4
            auto_respawn_when_flipped = true

        Preset.TRUCK:
            drivetrain = Drivetrain.RWD
            mass_kg = 3000.0
            peak_torque_nm = 600.0
            max_speed_kmh = 140.0
            friction_slip = 9.0
            stiffness_front = 70.0
            stiffness_rear = 70.0
            suspension_max_force = 18000.0
            max_steer_angle_low_speed = 28.0
            max_steer_angle_high_speed = 4.0
            steer_speed = 2.0
            brake_force = 70.0
            yaw_stability = 0.4
            anti_roll = 1.5
            drag_coefficient = 0.6
            abs_enabled = true

        _:
            pass


func _physics_process(delta: float) -> void:
    if live_tuning:
        apply_settings()

    _update_ground_state()
    _update_track_progress()
    _update_speed(delta)
    _read_input(delta)
    _update_gearbox(delta)
    _compute_pedals()
    _update_steering(delta)
    _update_boost(delta)
    _update_slipstream(delta)
    _update_drive()
    _update_brakes()
    _update_grip(delta)
    _update_drift(delta)
    _apply_aero_and_stability(delta)
    _update_recovery(delta)
    _update_lights()
    _update_pad_boost(delta)
    _update_debug_display(delta)

    _prev_velocity = linear_velocity


func _process(delta: float) -> void:
    _update_camera(delta)
    _update_audio_and_effects(delta)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
    if _tp_pending:
        state.transform = _tp_transform
        state.linear_velocity = Vector3.ZERO
        state.angular_velocity = Vector3.ZERO
        _tp_pending = false


# ---------------------------------------------------------
# INPUT
# ---------------------------------------------------------

## Called by the race manager: false = hold on the grid, true = go.
func set_race_enabled(enabled: bool) -> void:
    can_race = enabled
    if enabled:
        _ai_reaction_left = randf_range(ai_reaction_min, maxf(ai_reaction_min, ai_reaction_max))


func _is_ai_controlled() -> bool:
    return autopilot or not is_player


func _smooth(current: float, target: float, rise: float, fall: float, delta: float) -> float:
    var rate := rise if absf(target) > absf(current) else fall
    if rate <= 0.0:
        return target
    return move_toward(current, target, rate * delta)


func _read_input(delta: float) -> void:
    if not can_race:             # holding on the grid
        _throttle = 0.0
        _brake_in = 0.0
        _handbrake = 1.0
        _steer_input = 0.0
        _boost_held = false
        _ai_boost = false
        return

    if _is_ai_controlled():
        if ai_builtin:
            _ai_update(delta)
        _throttle = ai_throttle
        _brake_in = ai_brake
        _handbrake = 0.0
        _steer_input = ai_steer
        _boost_held = _ai_boost
        return

    _throttle = _smooth(_throttle, Input.get_action_strength(action_accelerate), throttle_rise, throttle_fall, delta)
    _brake_in = _smooth(_brake_in, Input.get_action_strength(action_brake), brake_rise, brake_fall, delta)
    _handbrake = Input.get_action_strength(action_handbrake)

    var raw := Input.get_axis(action_turn_right, action_turn_left)

    if absf(raw) < steering_deadzone:
        raw = 0.0

    raw = signf(raw) * pow(absf(raw), steer_input_exponent)
    _steer_input = _smooth(_steer_input, raw, steer_input_rise, steer_input_fall, delta)

    _boost_held = Input.is_action_pressed(action_boost)

    if _action_just_pressed(action_headlights):
        lights_on = not lights_on
        _apply_headlights()

    if _action_just_pressed(action_toggle_debug):
        debug_enabled = not debug_enabled
        _debug_timer = 0.0

    if _action_just_pressed(action_reset):
        respawn_on_track()


func _action_just_pressed(action: StringName) -> bool:
    return action != &"" and InputMap.has_action(action) and Input.is_action_just_pressed(action)


func _register_default_actions() -> void:
    if auto_register_turn_actions:
        _ensure_action(action_turn_left, [KEY_A, KEY_LEFT], JOY_AXIS_LEFT_X, -1.0)
        _ensure_action(action_turn_right, [KEY_D, KEY_RIGHT], JOY_AXIS_LEFT_X, 1.0)

    if auto_register_other_actions:
        _ensure_action(action_accelerate, [KEY_W, KEY_UP], JOY_AXIS_TRIGGER_RIGHT, 1.0)
        _ensure_action(action_brake, [KEY_S, KEY_DOWN], JOY_AXIS_TRIGGER_LEFT, 1.0)
        _ensure_action(action_handbrake, [KEY_SPACE], -1, 0.0, JOY_BUTTON_X)
        _ensure_action(action_boost, [KEY_SHIFT], -1, 0.0, JOY_BUTTON_A)
        _ensure_action(action_shift_up, [KEY_E], -1, 0.0, JOY_BUTTON_RIGHT_SHOULDER)
        _ensure_action(action_shift_down, [KEY_Q], -1, 0.0, JOY_BUTTON_LEFT_SHOULDER)
        _ensure_action(action_reset, [KEY_R], -1, 0.0, JOY_BUTTON_Y)
        _ensure_action(action_headlights, [KEY_L], -1, 0.0, JOY_BUTTON_DPAD_UP)


func _ensure_action(action: StringName, keys: Array, joy_axis: int = -1, joy_axis_value: float = 0.0, joy_button: int = -1) -> void:
    if action == &"" or InputMap.has_action(action):
        return

    InputMap.add_action(action, 0.2)

    for k in keys:
        var key_event := InputEventKey.new()
        key_event.physical_keycode = k as Key
        InputMap.action_add_event(action, key_event)

    if joy_axis >= 0:
        var joy_motion := InputEventJoypadMotion.new()
        joy_motion.axis = joy_axis as JoyAxis
        joy_motion.axis_value = joy_axis_value
        InputMap.action_add_event(action, joy_motion)

    if joy_button >= 0:
        var joy_btn := InputEventJoypadButton.new()
        joy_btn.button_index = joy_button as JoyButton
        InputMap.action_add_event(action, joy_btn)


# ---------------------------------------------------------
# WHEELS AND GROUND
# ---------------------------------------------------------

func _collect_wheels() -> void:
    _wheels.clear()
    _front.clear()
    _rear.clear()

    for child in get_children():
        if child is VehicleWheel3D:
            _wheels.append(child as VehicleWheel3D)

    if _wheels.is_empty():
        push_warning("CarController: no VehicleWheel3D direct children found.")
        return

    var any_steering := false
    var mean_z := 0.0

    for wheel in _wheels:
        mean_z += wheel.position.z
        if wheel.use_as_steering:
            any_steering = true

    mean_z /= float(_wheels.size())

    if not any_steering and auto_detect_front_wheels:
        for wheel in _wheels:
            if wheel.position.z > mean_z:
                wheel.use_as_steering = true

    var front_z := 0.0
    var rear_z := 0.0

    for wheel in _wheels:
        if wheel.use_as_steering:
            _front.append(wheel)
            front_z += wheel.position.z
        else:
            _rear.append(wheel)
            rear_z += wheel.position.z

    if _front.is_empty():
        push_warning("CarController: no steering wheels found. Tick 'Use As Steering' on the front wheels.")

    if not _front.is_empty() and not _rear.is_empty():
        _wheelbase = maxf(absf(front_z / float(_front.size()) - rear_z / float(_rear.size())), 0.5)

    _surface_mult.resize(_wheels.size())
    _surface_mult.fill(1.0)


func _update_ground_state() -> void:
    grounded_wheels = 0
    var skid_sum := 0.0
    var drag_sum := 0.0

    for i in _wheels.size():
        var wheel := _wheels[i]
        var mult := 1.0
        var drag := 0.0

        if wheel.is_in_contact():
            grounded_wheels += 1
            skid_sum += wheel.get_skidinfo()

            var body := wheel.get_contact_body()
            if body != null:
                for key in surface_grip:
                    if body.is_in_group(StringName(str(key))):
                        mult = minf(mult, float(surface_grip[key]))
                for key in surface_drag:
                    if body.is_in_group(StringName(str(key))):
                        drag = maxf(drag, float(surface_drag[key]))
        else:
            skid_sum += 1.0

        _surface_mult[i] = mult
        drag_sum += drag

    is_grounded = grounded_wheels > 0

    if not _wheels.is_empty():
        _avg_skid = skid_sum / float(_wheels.size())
        _surface_drag = drag_sum / float(_wheels.size())

    _slip_amount = clampf(1.0 - _avg_skid, 0.0, 1.0)


# ---------------------------------------------------------
# SPEED AND RPM
# The car's visible forward direction is local +Z.
# ---------------------------------------------------------

func _update_speed(delta: float) -> void:
    speed_ms = linear_velocity.length()
    speed_kmh = speed_ms * 3.6

    forward_speed = linear_velocity.dot(global_basis.z)

    var pool := _traction if not _traction.is_empty() else _wheels
    var wheel_rpm := 0.0

    for wheel in pool:
        wheel_rpm += absf(wheel.get_rpm())

    if not pool.is_empty():
        wheel_rpm /= float(pool.size())

    var target_rpm := maxf(
        idle_rpm,
        wheel_rpm * _current_ratio() * final_drive
    )

    if gear == 0:
        target_rpm = maxf(target_rpm, lerpf(idle_rpm, max_rpm * 0.95, clampf(_throttle, 0.0, 1.0)))

    rpm = lerpf(
        rpm,
        minf(target_rpm, max_rpm * 1.03),
        1.0 - exp(-rpm_smoothing * delta)
    )


func _current_ratio() -> float:
    if gear == -1:
        return reverse_ratio

    if gear >= 1 and gear <= gear_ratios.size():
        return gear_ratios[gear - 1]

    return 0.0


# ---------------------------------------------------------
# GEARBOX & COMMAND (uid://c542bvjlmhcss)
# ---------------------------------------------------------

func _resolve_gear_command_uid() -> void:
    if gear_command == null and ResourceLoader.exists(COMMAND_UID):
        gear_command = ResourceLoader.load(COMMAND_UID)


## Dispatch a command to gear_command (or a Node in group "gear_command") and/or execute built-in gear commands.
## Supported command strings: "shift_up", "shift_down", "neutral", "reverse", "first", "toggle_auto", "reset".
func run_command(command_name: StringName, payload: Variant = null) -> bool:
    if gear_command == null:
        _resolve_gear_command_uid()

    var dispatched := false

    if gear_command != null and gear_command_method != &"" and gear_command.has_method(gear_command_method):
        gear_command.call(gear_command_method, command_name, self, payload)
        dispatched = true

    var cmd_node := get_tree().get_first_node_in_group(&"gear_command")
    if cmd_node != null and gear_command_method != &"" and cmd_node.has_method(gear_command_method):
        cmd_node.call(gear_command_method, command_name, self, payload)
        dispatched = true

    match String(command_name):
        "shift_up":
            shift_up()
            return true
        "shift_down":
            shift_down()
            return true
        "neutral":
            _set_gear(0)
            return true
        "reverse":
            if absf(forward_speed) < 2.0:
                _set_gear(-1)
            return true
        "first":
            if gear_ratios.size() >= 1 and absf(forward_speed) < 2.0:
                _set_gear(1)
            return true
        "toggle_auto":
            automatic = not automatic
            return true
        "reset":
            respawn_on_track()
            return true
        _:
            return dispatched


func shift_up() -> void:
    var max_gear := gear_ratios.size()
    if gear == -1:
        if manual_neutral_gear:
            _set_gear(0)
        elif absf(forward_speed) < 2.0 and max_gear >= 1:
            _set_gear(1)
    elif gear == 0:
        if absf(forward_speed) < 2.0 and max_gear >= 1:
            _set_gear(1)
    elif gear < max_gear:
        _set_gear(gear + 1)


func shift_down() -> void:
    if gear > 1:
        _set_gear(gear - 1)
    elif gear == 1:
        if manual_neutral_gear:
            _set_gear(0)
        elif absf(forward_speed) < 2.0:
            _set_gear(-1)
    elif gear == 0:
        if absf(forward_speed) < 2.0:
            _set_gear(-1)


func _use_auto() -> bool:
    return automatic or _is_ai_controlled()


func _set_gear(new_gear: int) -> void:
    var clamped_gear := clampi(new_gear, -1, gear_ratios.size())
    if clamped_gear == gear:
        return

    var prev_gear := gear
    gear = clamped_gear
    _shift_timer = shift_time
    _since_shift = 0.0
    gear_changed.emit(gear)

    if gear_command != null and gear_command.has_method(&"on_gear_changed"):
        gear_command.call(&"on_gear_changed", self, prev_gear, gear)


func _update_gearbox(delta: float) -> void:
    _shift_timer = maxf(_shift_timer - delta, 0.0)
    _since_shift += delta

    if _use_auto():
        if gear >= 1 and _shift_timer <= 0.0 and _since_shift >= min_time_between_shifts:
            if rpm > auto_upshift_rpm and gear < gear_ratios.size():
                _set_gear(gear + 1)

            elif rpm < auto_downshift_rpm and gear > 1:
                _set_gear(gear - 1)

            elif kickdown_enabled and gear > 1 and _throttle >= kickdown_throttle and rpm < peak_torque_rpm * 0.85:
                var lower_ratio := gear_ratios[gear - 2]
                var upper_ratio := gear_ratios[gear - 1]
                var predicted := rpm * lower_ratio / maxf(upper_ratio, 0.01)

                if predicted < max_rpm * 0.92:
                    _set_gear(gear - 1)

    elif not _is_ai_controlled():
        if _action_just_pressed(action_shift_up):
            run_command(&"shift_up")
        elif _action_just_pressed(action_shift_down):
            run_command(&"shift_down")


func _compute_pedals() -> void:
    var auto_reverse := _use_auto() and automatic_reverse and not _is_ai_controlled()

    _drive = _throttle
    _brake_cmd = _brake_in

    if auto_reverse:
        if gear == -1:
            # In reverse the brake pedal is the "gas" and the gas pedal is the brake.
            if _throttle > 0.05 and _brake_in < 0.05 and forward_speed > -0.5:
                _set_gear(1)
                _drive = _throttle
                _brake_cmd = 0.0
            else:
                _drive = _brake_in
                _brake_cmd = _throttle if forward_speed < -0.5 else 0.0

        elif gear >= 1:
            if _brake_in > 0.05 and _throttle < 0.05 and forward_speed < 0.5:
                _set_gear(-1)
                _drive = _brake_in
                _brake_cmd = 0.0

    if _shift_timer > 0.0 or gear == 0:
        _drive = 0.0


# ---------------------------------------------------------
# STEERING
# ---------------------------------------------------------

func _max_steer_rad() -> float:
    var speed_factor := clampf(
        absf(forward_speed) * 3.6 / maxf(steer_reduce_speed_kmh, 1.0),
        0.0,
        1.0
    )

    speed_factor = pow(speed_factor, steer_curve)

    var degrees := lerpf(
        max_steer_angle_low_speed,
        max_steer_angle_high_speed,
        speed_factor
    )

    if is_drifting or _hb_factor > 0.3:
        degrees += drift_steer_bonus_deg

    return deg_to_rad(degrees)


func _update_steering(delta: float) -> void:
    var max_angle := _max_steer_rad()
    var target := _steer_input * max_angle

    if countersteer_assist > 0.0 and forward_speed > 3.0 and is_grounded:
        # Steer toward where the car is actually going.
        var lateral_speed := linear_velocity.dot(global_basis.x)
        var slip_angle := atan2(lateral_speed, forward_speed)
        target += slip_angle * countersteer_assist

    target = clampf(target, -max_angle, max_angle)

    var rate := steer_speed

    if absf(target) < absf(_steer):
        rate = steer_return_speed

    _steer = move_toward(_steer, target, rate * delta)
    steering = _steer


# ---------------------------------------------------------
# ENGINE AND DRIVE
# ---------------------------------------------------------

func _torque_at(current_rpm: float) -> float:
    if current_rpm >= max_rpm:
        return 0.0

    var factor: float

    if torque_curve != null:
        factor = torque_curve.sample_baked(
            clampf(inverse_lerp(idle_rpm, max_rpm, current_rpm), 0.0, 1.0)
        )
    elif current_rpm < peak_torque_rpm:
        factor = lerpf(
            low_end_torque,
            1.0,
            inverse_lerp(idle_rpm, peak_torque_rpm, current_rpm)
        )
    else:
        factor = lerpf(
            1.0,
            high_end_torque,
            inverse_lerp(peak_torque_rpm, max_rpm, current_rpm)
        )

    return peak_torque_nm * clampf(factor, 0.0, 1.0)


func _update_drive() -> void:
    var ratio := _current_ratio()
    var force := 0.0

    var pool := _traction if not _traction.is_empty() else _wheels

    if ratio > 0.0 and _drive > 0.0 and not pool.is_empty():
        var average_radius := 0.0
        var average_skid := 0.0

        for wheel in pool:
            average_radius += wheel.wheel_radius
            average_skid += wheel.get_skidinfo()

        average_radius /= float(pool.size())
        average_skid /= float(pool.size())

        var total_wheel_force := (
            _torque_at(rpm)
            * _drive
            * ratio
            * final_drive
            * drivetrain_efficiency
            / maxf(average_radius, 0.05)
        )

        force = total_wheel_force / float(pool.size())
        force *= power_multiplier

        if is_boosting:
            force *= boost_power_multiplier

        if traction_control and average_skid < traction_control_threshold:
            force *= lerpf(
                1.0,
                average_skid,
                traction_control_strength
            )

        var speed_limit := reverse_max_speed_kmh if gear == -1 else max_speed_kmh

        if is_boosting and gear != -1:
            speed_limit += boost_speed_bonus_kmh

        if gear != -1:
            speed_limit += slipstream_speed_bonus_kmh * _slipstream

        if absf(forward_speed) * 3.6 >= speed_limit:
            force = 0.0

        if gear == -1:
            force = -force

    engine_force = force

    if is_boosting and _drive > 0.0 and gear != -1:
        apply_central_force(global_basis.z * boost_extra_force)


# ---------------------------------------------------------
# BRAKES
# ---------------------------------------------------------

func _update_brakes() -> void:
    var main_brake := _brake_cmd * brake_force

    var front_brake := main_brake * brake_bias * 2.0
    var rear_brake := main_brake * (1.0 - brake_bias) * 2.0

    var engine_brake := 0.0

    if _drive < 0.05 and gear >= 1:
        engine_brake = engine_brake_force * clampf(
            rpm / maxf(max_rpm, 1.0),
            0.0,
            1.0
        )

    rear_brake = maxf(
        rear_brake,
        _handbrake * handbrake_force
    )

    brake = 0.0

    var abs_active := abs_enabled and _brake_cmd > 0.05 and speed_ms > 3.0

    for wheel in _front:
        var amount := front_brake
        if abs_active and wheel.get_skidinfo() < abs_threshold:
            amount *= abs_release
        wheel.brake = amount

        if wheel.use_as_traction:
            wheel.brake += engine_brake

    for wheel in _rear:
        var amount := rear_brake
        # ABS never fights the handbrake. Drifting stays possible.
        if abs_active and _handbrake < 0.05 and wheel.get_skidinfo() < abs_threshold:
            amount *= abs_release
        wheel.brake = amount

        if wheel.use_as_traction:
            wheel.brake += engine_brake


# ---------------------------------------------------------
# TYRE GRIP
# ---------------------------------------------------------

func _update_grip(delta: float) -> void:
    _hb_factor = move_toward(
        _hb_factor,
        _handbrake,
        handbrake_grip_response * delta
    )

    if tyre_wear_enabled and is_grounded and speed_ms > 2.0:
        tyre_wear = minf(tyre_wear + tyre_wear_rate * _slip_amount * delta, 1.0)

    var wear_factor := 1.0 - tyre_wear_grip_loss * tyre_wear

    var rear_multiplier := (
        rear_grip_multiplier
        * lerpf(1.0, handbrake_rear_grip, _hb_factor)
        * (1.0 - power_oversteer * _drive)
    )

    var base := friction_slip * global_grip_multiplier * wear_factor

    for i in _wheels.size():
        var wheel := _wheels[i]
        var surface := _surface_mult[i] if i < _surface_mult.size() else 1.0

        if _front.has(wheel):
            wheel.wheel_friction_slip = base * front_grip_multiplier * surface
        else:
            wheel.wheel_friction_slip = base * rear_multiplier * surface


# ---------------------------------------------------------
# DRIFT
# ---------------------------------------------------------

func _update_drift(delta: float) -> void:
    var drifting_now := false

    if is_grounded and speed_kmh > drift_min_speed_kmh and forward_speed > 1.0:
        var lateral_speed := linear_velocity.dot(global_basis.x)
        drift_angle_deg = rad_to_deg(atan2(lateral_speed, forward_speed))
        drifting_now = absf(drift_angle_deg) > drift_angle_threshold
    else:
        drift_angle_deg = 0.0

    is_drifting = drifting_now

    if is_drifting:
        drift_time += delta

        if drift_charges_boost and boost_enabled and not is_boosting:
            var gain := drift_boost_gain_per_sec * clampf(absf(drift_angle_deg) / 30.0, 0.0, 1.5) * delta
            add_boost(gain)
    else:
        drift_time = 0.0

    if is_drifting != _was_drifting:
        _was_drifting = is_drifting
        drift_changed.emit(is_drifting)


# ---------------------------------------------------------
# BOOST
# ---------------------------------------------------------

func _update_boost(delta: float) -> void:
    if not boost_enabled:
        is_boosting = false
        return

    if is_boosting:
        if not _boost_held or boost_amount <= 0.0:
            is_boosting = false

    elif _boost_held and boost_amount >= boost_min_to_start:
        is_boosting = true

    var previous_amount := boost_amount

    if is_boosting:
        boost_amount = maxf(boost_amount - boost_drain_per_sec * delta, 0.0)
        _boost_regen_timer = boost_regen_delay

    else:
        _boost_regen_timer = maxf(_boost_regen_timer - delta, 0.0)

        if _boost_regen_timer <= 0.0:
            boost_amount = minf(
                boost_amount + boost_regen_per_sec * delta,
                boost_capacity
            )

    if not is_equal_approx(previous_amount, boost_amount):
        boost_changed.emit(boost_amount, boost_capacity)


## Adds fuel to the boost tank (pickups, drift reward, etc).
func add_boost(amount: float) -> void:
    if amount == 0.0:
        return

    var before := boost_amount
    boost_amount = clampf(boost_amount + amount, 0.0, boost_capacity)

    if not is_equal_approx(before, boost_amount):
        boost_changed.emit(boost_amount, boost_capacity)


## Boost pad / zone. accel is in m/s², duration in seconds.
func apply_boost(accel: float, duration: float, speed_bonus_kmh: float = 40.0) -> void:
    _pad_accel = accel
    _pad_time = duration
    _pad_speed_bonus = speed_bonus_kmh


func _update_pad_boost(delta: float) -> void:
    if _pad_time <= 0.0:
        return

    _pad_time -= delta

    if forward_speed * 3.6 < max_speed_kmh + _pad_speed_bonus:
        apply_central_force(global_basis.z * _pad_accel * mass)


# ---------------------------------------------------------
# SLIPSTREAM
# ---------------------------------------------------------

func _update_slipstream(delta: float) -> void:
    var target := 0.0

    if slipstream_enabled and speed_ms > 12.0 and is_grounded:
        var to_local := global_transform.affine_inverse()

        for other in get_tree().get_nodes_in_group(RACER_GROUP):
            if other == self or not other is Node3D:
                continue

            var rel: Vector3 = to_local * (other as Node3D).global_position

            if rel.z > 3.0 and rel.z < slipstream_range and absf(rel.y) < 3.0:
                var width := slipstream_width + rel.z * 0.05
                if absf(rel.x) < width:
                    var closeness := 1.0 - rel.z / slipstream_range
                    var centered := 1.0 - absf(rel.x) / width
                    target = maxf(target, closeness * (0.4 + 0.6 * centered))

    _slipstream = move_toward(_slipstream, target, 2.0 * delta)


# ---------------------------------------------------------
# AERODYNAMICS AND STABILITY
# ---------------------------------------------------------

func _apply_aero_and_stability(delta: float) -> void:
    if speed_ms > 0.5:
        var speed_squared := speed_ms * speed_ms
        var drag := drag_coefficient * (1.0 - slipstream_drag_reduction * _slipstream)

        apply_central_force(-linear_velocity.normalized() * drag * speed_squared)
        apply_central_force(-global_basis.y * downforce_coefficient * speed_squared)

    if is_grounded and speed_ms > 0.3:
        var resistance := rolling_resistance + _surface_drag

        if resistance > 0.0:
            apply_central_force(-linear_velocity.normalized() * resistance * mass_kg * GRAVITY)

    angular_damp = angular_damping_ground if is_grounded else angular_damping_air

    if is_grounded:
        var up := global_basis.y

        if yaw_stability > 0.0:
            var strength := yaw_stability * mass_kg * (1.0 - _hb_factor)
            apply_torque(-up * up.dot(angular_velocity) * strength)

        if anti_roll > 0.0:
            var roll_rate := angular_velocity.dot(global_basis.z)
            apply_torque(-global_basis.z * roll_rate * anti_roll * mass_kg)

        if stability_control > 0.0 and forward_speed > 5.0 and _hb_factor < 0.3:
            var slip := atan2(linear_velocity.dot(global_basis.x), forward_speed)
            var speed_scale := clampf(speed_ms / 20.0, 0.0, 1.0)
            # Positive slip = travelling to the car's left, so turn the nose left (+Y torque).
            apply_torque(Vector3.UP * slip * stability_control * mass_kg * 5.0 * speed_scale)

    elif air_control > 0.0 and can_race:
        var pitch_input := _drive - _brake_cmd
        var torque := Vector3.ZERO
        torque += global_basis.x * pitch_input
        torque += -global_basis.z * _steer_input
        apply_torque(torque * air_control * mass_kg * 3.0)


# ---------------------------------------------------------
# RECOVERY
# ---------------------------------------------------------

## Remember a place to respawn at (call this from your checkpoint / lap manager).
func set_respawn_point(t: Transform3D) -> void:
    _respawn_transform = t
    _has_respawn_point = true


## Put the car back on the track, upright, with zero speed.
## Uses the respawn point if one was set, otherwise the nearest spot on the track line, otherwise the current spot.
func respawn_on_track() -> void:
    var t := global_transform

    if _has_respawn_point:
        t = _respawn_transform

    elif _line_valid:
        var n := _line_pts.size()
        var i := _line_idx
        var tangent := _line_pts[_wrap_idx(i + 2)] - _line_pts[_wrap_idx(i - 1)]

        if tangent.length() < 0.01:
            tangent = global_basis.z

        tangent = tangent.normalized()
        t = Transform3D(Basis.looking_at(-tangent, Vector3.UP), _line_pts[i] + Vector3.UP * respawn_height)

    else:
        var forward := global_basis.z
        forward.y = 0.0

        if forward.length() < 0.1:
            forward = Vector3.BACK

        forward = forward.normalized()
        t = Transform3D(Basis.looking_at(-forward, Vector3.UP), global_position + Vector3.UP * respawn_height)

    _tp_transform = t
    _tp_pending = true

    _steer = 0.0
    steering = 0.0
    engine_force = 0.0
    _flip_timer = 0.0
    _ai_stuck = 0.0
    rpm = idle_rpm
    _set_gear(1)
    respawned.emit()


func _update_recovery(delta: float) -> void:
    if kill_plane_enabled and global_position.y < kill_plane_y:
        respawn_on_track()
        return

    if auto_respawn_when_flipped or _is_ai_controlled():
        var upright := global_basis.y.dot(Vector3.UP)

        if upright < flip_upright_threshold and speed_ms < 3.0:
            _flip_timer += delta
        else:
            _flip_timer = 0.0

        if _flip_timer >= flip_respawn_time:
            respawn_on_track()


func _on_body_entered(body: Node) -> void:
    var lost := (_prev_velocity - linear_velocity).length()

    if lost < min_impact_speed:
        return

    collided.emit(lost, body)

    if is_player and not autopilot:
        _shake = maxf(_shake, clampf(lost / 15.0, 0.0, 1.0) * camera_shake_on_impact)


# ---------------------------------------------------------
# TRACK LINE (used by the AI, race progress and respawn)
# ---------------------------------------------------------

func _wrap_idx(i: int) -> int:
    var n := _line_pts.size()

    if n == 0:
        return 0

    if _line_closed:
        return posmod(i, n)

    return clampi(i, 0, n - 1)


func _build_track_line() -> void:
    _line_pts = PackedVector3Array()
    _line_valid = false

    var path := ai_path

    if path == null:
        path = get_tree().get_first_node_in_group(&"race_path") as Path3D

    if path != null and path.curve != null and path.curve.get_baked_length() > 5.0:
        var length := path.curve.get_baked_length()
        var count := maxi(int(length / maxf(track_line_spacing, 0.25)), 8)

        for i in count:
            var offset := float(i) * length / float(count)
            _line_pts.append(path.global_transform * path.curve.sample_baked(offset))

        _line_closed = ai_loop

    else:
        var points: Array = get_tree().get_nodes_in_group(&"ai_waypoint").filter(
            func(n): return n is Node3D
        )

        points.sort_custom(func(a, b): return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)

        for p in points:
            _line_pts.append((p as Node3D).global_position)

        _line_closed = ai_loop

    var n := _line_pts.size()

    if n < 4:
        _line_pts = PackedVector3Array()
        return

    _line_cum = PackedFloat32Array()
    _line_cum.resize(n)
    _line_cum[0] = 0.0

    for i in range(1, n):
        _line_cum[i] = _line_cum[i - 1] + _line_pts[i].distance_to(_line_pts[i - 1])

    _line_len = _line_cum[n - 1]

    if _line_closed:
        _line_len += _line_pts[0].distance_to(_line_pts[n - 1])

    _line_valid = true
    _line_idx = _nearest_line_index_full()

    # Cars on the grid sit just before the line's start, so count them as "lap -1".
    _line_laps = -1 if (_line_closed and _line_idx > n / 2) else 0
    _update_race_progress()


func _nearest_line_index_full() -> int:
    var best := 0
    var best_d := INF

    for i in _line_pts.size():
        var d := _line_pts[i].distance_squared_to(global_position)

        if d < best_d:
            best_d = d
            best = i

    return best


func _update_track_progress() -> void:
    if not _line_valid:
        return

    var n := _line_pts.size()
    var best := _line_idx
    var best_d := INF
    var window_back := 10
    var window_fwd := 40

    for k in range(-window_back, window_fwd + 1):
        var i := _wrap_idx(_line_idx + k)
        var d := _line_pts[i].distance_squared_to(global_position)

        if d < best_d:
            best_d = d
            best = i

    # A teleport or a huge shortcut: search the whole line again.
    if best_d > 40.0 * 40.0:
        best = _nearest_line_index_full()

    if _line_closed:
        if _line_idx > n * 3 / 4 and best < n / 4:
            _line_laps += 1
        elif _line_idx < n / 4 and best > n * 3 / 4:
            _line_laps -= 1

    _line_idx = best
    _update_race_progress()


func _update_race_progress() -> void:
    if _line_valid:
        race_progress = float(_line_laps) * _line_len + _line_cum[_line_idx]


## Distance along the track line, including laps. Compare two cars to get who is ahead.
func get_race_progress() -> float:
    return race_progress


# ---------------------------------------------------------
# BUILT-IN AI
# ---------------------------------------------------------

func _ai_update(delta: float) -> void:
    if not _line_valid:
        if not _ai_warned:
            _ai_warned = true
            push_warning("CarController: AI has no track line. Add a Path3D to group 'race_path' (or Marker3Ds to group 'ai_waypoint'), or set ai_builtin = false and drive the car with ai_throttle / ai_brake / ai_steer.")
        ai_throttle = 0.0
        ai_brake = 0.0
        ai_steer = 0.0
        _ai_boost = false
        return

    if _ai_reaction_left > 0.0:
        _ai_reaction_left -= delta
        ai_throttle = 0.0
        ai_brake = 0.0
        ai_steer = 0.0
        _ai_boost = false
        return

    var n := _line_pts.size()
    var spacing := _line_len / float(n)
    var skill := _ai_skill_eff
    var skill_grip := lerpf(0.7, 1.0, skill)

    # --- Aim point ---
    var look := ai_lookahead_min + speed_ms * ai_lookahead_time
    var target_idx := _wrap_idx(_line_idx + maxi(int(look / spacing), 1))
    var target := _line_pts[target_idx]

    var tangent := _line_pts[_wrap_idx(target_idx + 1)] - _line_pts[_wrap_idx(target_idx - 1)]
    var side := tangent.cross(Vector3.UP)
    side = side.normalized() if side.length() > 0.001 else Vector3.ZERO

    # --- Lane: personal offset plus keeping clear of other cars ---
    var lane_goal := _ai_lane_base
    var inverse := global_transform.affine_inverse()
    var side_in_car := global_basis.x.dot(side)

    if ai_avoid_cars:
        for other in get_tree().get_nodes_in_group(RACER_GROUP):
            if other == self or not other is Node3D:
                continue

            var rel: Vector3 = inverse * (other as Node3D).global_position

            if rel.z > 1.5 and rel.z < ai_avoid_distance and absf(rel.x) < 2.2 and absf(rel.y) < 3.0:
                var away := -1.0 if rel.x >= 0.0 else 1.0
                var in_side := away if side_in_car >= 0.0 else -away
                lane_goal += in_side * ai_avoid_amount * (1.0 - rel.z / ai_avoid_distance)

    _ai_lane = move_toward(_ai_lane, lane_goal, ai_lane_change_speed * delta)
    target += side * _ai_lane

    # --- Steering (pure pursuit) ---
    var local_target := inverse * target
    var distance := maxf(local_target.length(), 1.0)
    var alpha := atan2(local_target.x, local_target.z)
    var wheel_angle := atan(2.0 * _wheelbase * sin(alpha) / distance)
    var steer_cmd := clampf(wheel_angle / maxf(_max_steer_rad(), 0.01) * ai_steer_gain, -1.0, 1.0)

    # Less skilled drivers wobble a little.
    var t := Time.get_ticks_msec() * 0.001
    steer_cmd += sin(t * 1.7 + _ai_noise_phase) * (1.0 - skill) * 0.12
    ai_steer = clampf(move_toward(ai_steer, steer_cmd, 6.0 * delta), -1.0, 1.0)

    # --- Target speed from the corners ahead ---
    var max_ms := max_speed_kmh / 3.6
    var corner_limit := max_ms
    var span := maxi(int(8.0 / spacing), 1)
    var lat_accel := ai_cornering_grip_g * GRAVITY * skill_grip * clampf(global_grip_multiplier, 0.3, 1.5)

    for dist in [10.0, 25.0, 45.0, 70.0, 100.0, 140.0]:
        var idx := _wrap_idx(_line_idx + int(dist / spacing))
        var t0 := (_line_pts[idx] - _line_pts[_wrap_idx(idx - span)]).normalized()
        var t1 := (_line_pts[_wrap_idx(idx + span)] - _line_pts[idx]).normalized()
        var curvature := t0.angle_to(t1) / maxf(span * spacing, 0.5)
        var safe_ms := sqrt(lat_accel / maxf(curvature, 0.0004))
        var allowed := sqrt(safe_ms * safe_ms + 2.0 * ai_brake_decel * skill_grip * dist)
        corner_limit = minf(corner_limit, allowed)

    var speed_scale := lerpf(0.88, 1.0, skill)

    # Rubber banding against the player.
    if ai_rubber_band > 0.0 and not is_player:
        var player := get_tree().get_first_node_in_group(PLAYER_GROUP)

        if player != null and player != self and "race_progress" in player:
            var gap: float = float(player.race_progress) - race_progress
            speed_scale *= 1.0 + clampf(gap / ai_rubber_band_distance, -1.0, 1.0) * ai_rubber_band

    _ai_target_speed = minf(corner_limit, max_ms * speed_scale)

    # --- Pedals ---
    var error := _ai_target_speed - forward_speed

    if error > 0.5:
        ai_throttle = clampf(error * 0.6, 0.0, 1.0) * lerpf(0.9, 1.0, skill)
        ai_brake = 0.0
    elif error < -1.2:
        ai_throttle = 0.0
        ai_brake = clampf(-error * 0.25, 0.0, 1.0)
    else:
        ai_throttle = clampf(0.25 + error * 0.2, 0.0, 0.5)
        ai_brake = 0.0

    # --- Boost on long straights ---
    _ai_boost = (
        ai_use_boost
        and boost_enabled
        and boost_amount > boost_capacity * 0.5
        and corner_limit >= max_ms * 0.95
        and absf(ai_steer) < 0.12
        and forward_speed > 10.0
    ) or (is_boosting and boost_amount > 0.0 and corner_limit >= max_ms * 0.9)

    # --- Stuck? ---
    if speed_kmh < 3.0 and _ai_target_speed > 5.0 and _ai_reaction_left <= 0.0:
        _ai_stuck += delta

        if _ai_stuck >= ai_stuck_time:
            respawn_on_track()
    else:
        _ai_stuck = maxf(_ai_stuck - delta * 2.0, 0.0)


# ---------------------------------------------------------
# LIGHTS
# ---------------------------------------------------------

func _update_lights() -> void:
    if brake_lights:
        brake_lights.visible = _brake_cmd > 0.05 or _handbrake > 0.05

    if reverse_lights:
        reverse_lights.visible = gear == -1


func _apply_headlights() -> void:
    if headlights:
        headlights.visible = lights_on


## Turn the headlights on or off from code.
func set_headlights(on: bool) -> void:
    lights_on = on
    _apply_headlights()


# ---------------------------------------------------------
# CAMERA
# ---------------------------------------------------------

func _setup_camera() -> void:
    if camera == null:
        for child in get_children():
            if child is Camera3D:
                camera = child as Camera3D
                break

    if camera == null:
        return

    _cam_base_fov = camera.fov

    if camera_manage_current:
        if is_player and not autopilot:
            camera.current = true
        elif remove_camera_on_ai:
            camera.queue_free()
            camera = null
            return
        else:
            camera.current = false

    if camera_chase:
        camera.top_level = true
        _cam_pos = global_position + _heading_basis(global_basis.z) * camera_chase_offset
        _cam_yaw = atan2(global_basis.z.x, global_basis.z.z)


func _heading_basis(forward: Vector3) -> Basis:
    var flat := Vector3(forward.x, 0.0, forward.z)

    if flat.length() < 0.01:
        flat = Vector3.BACK

    return Basis(Vector3.UP, atan2(flat.x, flat.z))


func _update_camera(delta: float) -> void:
    if camera == null or not is_instance_valid(camera):
        return

    if camera_chase:
        var forward := global_basis.z
        var velocity_flat := Vector3(linear_velocity.x, 0.0, linear_velocity.z)

        if velocity_flat.length() > 6.0 and forward_speed > 0.0:
            forward = forward.lerp(velocity_flat.normalized(), camera_velocity_blend)

        var wanted_yaw := atan2(forward.x, forward.z)
        _cam_yaw = lerp_angle(_cam_yaw, wanted_yaw, 1.0 - exp(-camera_turn_speed * delta))

        var heading := Basis(Vector3.UP, _cam_yaw)
        var wanted_pos := global_position + heading * camera_chase_offset

        _cam_pos = _cam_pos.lerp(wanted_pos, 1.0 - exp(-camera_follow_speed * delta))
        camera.global_position = _cam_pos

        var look_at_point := global_position + Vector3.UP * camera_look_height + heading * Vector3(0.0, 0.0, camera_look_ahead)

        if not camera.global_position.is_equal_approx(look_at_point):
            camera.look_at(look_at_point, Vector3.UP)

    if camera_speed_fov:
        var speed_part := clampf(speed_kmh / maxf(max_speed_kmh, 1.0), 0.0, 1.0) * camera_fov_speed_gain
        var boost_part := camera_fov_boost_kick if (is_boosting or _pad_time > 0.0) else 0.0
        var wanted_fov := _cam_base_fov + speed_part + boost_part
        camera.fov = lerpf(camera.fov, wanted_fov, 1.0 - exp(-camera_fov_smoothing * delta))

    var shake_amount := _shake + camera_speed_shake * clampf(speed_kmh / maxf(max_speed_kmh, 1.0), 0.0, 1.0) * 0.15

    if shake_amount > 0.001:
        camera.h_offset = randf_range(-1.0, 1.0) * shake_amount * 0.15
        camera.v_offset = randf_range(-1.0, 1.0) * shake_amount * 0.15
        _shake = move_toward(_shake, 0.0, delta * 1.8)
    else:
        camera.h_offset = 0.0
        camera.v_offset = 0.0
        _shake = 0.0


# ---------------------------------------------------------
# AUDIO AND EFFECTS
# ---------------------------------------------------------

func _update_audio_and_effects(delta: float) -> void:
    var rpm_t := clampf(inverse_lerp(idle_rpm, max_rpm, rpm), 0.0, 1.0)

    if engine_audio:
        if not engine_audio.playing and can_race:
            engine_audio.play()

        engine_audio.pitch_scale = lerpf(engine_pitch_idle, engine_pitch_max, rpm_t)
        engine_audio.volume_db = lerpf(engine_volume_idle_db, engine_volume_full_db, clampf(_throttle, 0.0, 1.0))

    if skid_audio:
        var skid_t := clampf(inverse_lerp(smoke_slip_threshold, 1.0, _slip_amount), 0.0, 1.0)
        var audible := is_grounded and speed_ms > 4.0 and skid_t > 0.0

        if audible and not skid_audio.playing:
            skid_audio.play()

        skid_audio.volume_db = lerpf(-40.0, 0.0, skid_t) if audible else -80.0

    if wind_audio:
        if not wind_audio.playing:
            wind_audio.play()

        wind_audio.volume_db = lerpf(-40.0, -4.0, clampf(speed_kmh / maxf(wind_full_speed_kmh, 1.0), 0.0, 1.0))

    if boost_audio:
        var boosting_now := is_boosting or _pad_time > 0.0

        if boosting_now and not _boost_audio_was_on:
            boost_audio.play()

        _boost_audio_was_on = boosting_now

    if not tyre_smoke.is_empty():
        var per_wheel := tyre_smoke.size() == _wheels.size()

        for i in tyre_smoke.size():
            var emitter := tyre_smoke[i]

            if emitter == null:
                continue

            var slip := _slip_amount

            if per_wheel and _wheels[i].is_in_contact():
                slip = 1.0 - _wheels[i].get_skidinfo()
            elif per_wheel:
                slip = 0.0

            emitter.set("emitting", is_grounded and speed_ms > 3.0 and slip > smoke_slip_threshold)

    if not boost_particles.is_empty():
        var on := is_boosting or _pad_time > 0.0

        for emitter in boost_particles:
            if emitter != null:
                emitter.set("emitting", on)


# ---------------------------------------------------------
# HUD HELPERS
# ---------------------------------------------------------

## One-line summary of speed, gear, rpm and boost. Handy for a simple HUD label.
func get_debug_text() -> String:
    var gear_text := "R" if gear == -1 else ("N" if gear == 0 else str(gear))

    return "%d km/h | Gear %s | %d rpm | Boost %d%%" % [
        int(speed_kmh),
        gear_text,
        int(rpm),
        int(100.0 * boost_amount / maxf(boost_capacity, 0.01))
    ]


# ---------------------------------------------------------
# DEBUG OVERLAY
# ---------------------------------------------------------

func _create_debug_overlay() -> void:
    if not debug_enabled or not debug_on_screen:
        return

    _debug_canvas = CanvasLayer.new()
    _debug_canvas.name = "VehicleDebugCanvas"
    _debug_canvas.layer = 100
    add_child(_debug_canvas)

    _debug_label_left = Label.new()
    _debug_label_left.name = "VehicleDebugLeft"
    _debug_label_left.anchor_right = 0.5
    _debug_label_left.anchor_bottom = 1.0
    _debug_label_left.offset_left = 15.0
    _debug_label_left.offset_right = -10.0
    _debug_label_left.offset_top = 15.0
    _debug_label_left.offset_bottom = -15.0

    _debug_label_right = Label.new()
    _debug_label_right.name = "VehicleDebugRight"
    _debug_label_right.anchor_left = 0.5
    _debug_label_right.anchor_right = 1.0
    _debug_label_right.anchor_bottom = 1.0
    _debug_label_right.offset_left = 10.0
    _debug_label_right.offset_right = -15.0
    _debug_label_right.offset_top = 15.0
    _debug_label_right.offset_bottom = -15.0

    for label in [_debug_label_left, _debug_label_right]:
        label.add_theme_font_size_override("font_size", debug_font_size)
        label.add_theme_color_override("font_color", Color.WHITE)
        label.add_theme_color_override("font_outline_color", Color.BLACK)
        label.add_theme_constant_override("outline_size", 4)
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _debug_canvas.add_child(label)


func _update_debug_display(delta: float) -> void:
    if not debug_enabled:
        _set_debug_labels_visible(false)
        return

    _debug_timer -= delta

    if _debug_timer > 0.0:
        return

    _debug_timer = debug_interval

    var left := _build_debug_compact() if debug_mode == DebugMode.COMPACT else _build_debug_left()
    var right := "" if debug_mode == DebugMode.COMPACT else _build_debug_right()

    if debug_on_screen:
        if _debug_canvas == null:
            _create_debug_overlay()

        if _debug_label_left and _debug_label_right:
            _debug_label_left.visible = true
            _debug_label_right.visible = debug_mode == DebugMode.FULL
            _debug_label_left.text = left
            _debug_label_right.text = right
    else:
        _set_debug_labels_visible(false)

    if debug_in_console:
        print(left + "\n" + right)


func _set_debug_labels_visible(value: bool) -> void:
    if _debug_label_left:
        _debug_label_left.visible = value

    if _debug_label_right:
        _debug_label_right.visible = value


func _build_debug_compact() -> String:
    var text := get_debug_text()
    text += "\nDrift %d° | Tyres %d%% | Grip %.2f | %s" % [
        int(absf(drift_angle_deg)),
        int((1.0 - tyre_wear) * 100.0),
        _avg_skid,
        "AI" if _is_ai_controlled() else "Player"
    ]
    return text


func _build_debug_left() -> String:
    var gear_text := "R" if gear == -1 else ("N" if gear == 0 else str(gear))

    var local_velocity := global_basis.inverse() * linear_velocity
    var lateral_speed := linear_velocity.dot(global_basis.x)

    var text := ""

    text += "========== VEHICLE ==========\n"
    text += "Vehicle: %s\n" % name
    text += "Control: %s | Grid: %d | Can race: %s\n" % ["AI" if _is_ai_controlled() else "Player", grid_position, str(can_race)]
    text += "Position: %s\n" % global_position
    text += "Rotation: %s\n" % global_rotation_degrees

    text += "\n========== SPEED ==========\n"
    text += "Speed: %.2f km/h\n" % speed_kmh
    text += "Speed MS: %.2f\n" % speed_ms
    text += "Forward Speed (+Z): %.2f\n" % forward_speed
    text += "Lateral Speed: %.2f\n" % lateral_speed
    text += "Local Velocity: %s\n" % local_velocity
    text += "World Velocity: %s\n" % linear_velocity

    text += "\n========== STEERING ==========\n"
    text += "Steering Input: %.2f\n" % _steer_input
    text += "Steering Angle: %.2f degrees\n" % rad_to_deg(steering)
    text += "Vehicle Forward: %s\n" % global_basis.z
    text += "Angular Velocity: %s\n" % angular_velocity
    text += "Yaw Velocity: %.3f\n" % angular_velocity.y

    text += "\n========== INPUT ==========\n"
    text += "Throttle: %.2f\n" % _throttle
    text += "Brake: %.2f\n" % _brake_in
    text += "Handbrake: %.2f\n" % _handbrake
    text += "Boost Held: %s\n" % str(_boost_held)

    text += "\n========== ENGINE ==========\n"
    text += "Gear: %s\n" % gear_text
    text += "RPM: %.0f\n" % rpm
    text += "Engine Force: %.2f\n" % engine_force
    text += "Ratio: %.2f\n" % _current_ratio()
    text += "Drive Command: %.2f\n" % _drive
    text += "Brake Command: %.2f\n" % _brake_cmd
    text += "Shift Timer: %.2f\n" % _shift_timer
    text += "Traction Wheels: %d\n" % _traction.size()

    text += "\n========== BOOST ==========\n"
    text += "Boosting: %s\n" % str(is_boosting)
    text += "Boost: %.1f / %.1f\n" % [boost_amount, boost_capacity]
    text += "Slipstream: %.2f\n" % _slipstream

    text += "\n========== STABILITY ==========\n"
    text += "Yaw Stability: %.2f\n" % yaw_stability
    text += "Countersteer: %.2f\n" % countersteer_assist
    text += "Handbrake Grip: %.2f\n" % _hb_factor
    text += "Angular Damping: %.2f\n" % angular_damp
    text += "Drift: %s (%.1f°, %.1fs)\n" % [str(is_drifting), drift_angle_deg, drift_time]
    text += "Tyre Wear: %d%%\n" % int(tyre_wear * 100.0)
    text += "Surface Drag: %.3f\n" % _surface_drag

    if _line_valid:
        text += "\n========== TRACK / AI ==========\n"
        text += "Race Progress: %.1f m\n" % race_progress
        text += "Line Index: %d / %d (lap %d)\n" % [_line_idx, _line_pts.size(), _line_laps]

        if _is_ai_controlled():
            text += "AI Skill: %.2f\n" % _ai_skill_eff
            text += "AI Target Speed: %.1f km/h\n" % (_ai_target_speed * 3.6)
            text += "AI Lane: %.2f m\n" % _ai_lane
            text += "AI Stuck: %.1f s\n" % _ai_stuck

    text += "\nGrounded Wheels: %d / %d\n" % [grounded_wheels, _wheels.size()]

    return text


func _build_debug_right() -> String:
    var text := ""

    if not debug_show_wheels:
        return text

    text += "========== WHEEL DEBUG ==========\n"

    for wheel in _wheels:
        text += "\n--- %s ---\n" % wheel.name
        text += "Position: %s\n" % wheel.global_position
        text += "Steering: %s\n" % str(wheel.use_as_steering)
        text += "Traction: %s\n" % str(wheel.use_as_traction)
        text += "Contact: %s\n" % str(wheel.is_in_contact())
        text += "RPM: %.1f\n" % wheel.get_rpm()
        text += "Skid Info: %.3f\n" % wheel.get_skidinfo()
        text += "Brake: %.2f\n" % wheel.brake
        text += "Friction Slip: %.2f\n" % wheel.wheel_friction_slip

    text += "\n========== END DEBUG =========="

    return text
