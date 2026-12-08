extends VehicleBody3D
## Arcade/sim car controller for VehicleBody3D.
##
## SETUP
##   1. Attach this script to your VehicleBody3D node.
##   2. Make the VehicleWheel3D nodes DIRECT children of it.
##   3. Tick "Use As Steering" on the front wheels (the script reads this).
##   4. Add the input actions listed under "Input Actions" in Project Settings > Input Map.
##
## QUICK TUNING GUIDE (what to change when the car feels wrong)
##   Too slow / weak ........ raise Engine > Power Multiplier or Peak Torque Nm
##   Top speed too low ...... raise Engine > Max Speed Kmh
##   Wheels spin on launch .. raise Grip > Friction Slip, or turn on Traction Control
##   Understeers (plows) .... raise Grip > Front Grip Multiplier
##   Too twitchy / spins .... lower Steering > Max Steer Angle High Speed, raise Chassis > Yaw Stability
##   Won't drift ............ lower Grip > Rear Grip Multiplier or Handbrake Rear Grip
##   Rolls over easily ...... lower Chassis > Center Of Mass Offset (more negative Y), lower Suspension > Roll Influence
##   Bouncy suspension ...... raise Suspension > Damping Compression / Relaxation
##   Bottoms out ............ raise Suspension > Stiffness, or Suspension Travel

signal gear_changed(new_gear: int)
signal boost_changed(amount: float, capacity: float)

enum Drivetrain { RWD, FWD, AWD }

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
## If the turn actions don't exist yet, create them automatically (A / D keys and left stick).
@export var auto_register_turn_actions := true
## Optional: an Input Map action that shows/hides the debug overlay while playing. Leave empty to disable.
@export var action_toggle_debug: StringName = &""

# =========================================================
# CHASSIS
# =========================================================
@export_group("Chassis")

## Weight of the car. Heavier cars accelerate slower and are harder to turn.
@export_range(100.0, 5000.0, 10.0, "or_greater", "suffix:kg") var mass_kg := 1000.0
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
## Optional node that is shown while braking and hidden otherwise (assign your brake light mesh).
@export var brake_lights: Node3D

# =========================================================
# ENGINE
# =========================================================
@export_group("Engine")

## Which wheels receive power. RWD = rear (drifty), FWD = front (stable), AWD = all four (grippy).
@export var drivetrain: Drivetrain = Drivetrain.RWD
## Strongest twist the engine produces (at Peak Torque RPM). The main "how strong is the engine" number.
@export_range(10.0, 2000.0, 5.0, "or_greater", "suffix:Nm") var peak_torque_nm := 250.0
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
## Fraction of engine power that reaches the wheels (0 to 1). Lower = weaker car.
@export_range(0.1, 1.0, 0.01) var drivetrain_efficiency := 0.85
## Simple strength knob. 1 = normal, 2 = twice the force. Easiest way to make the car faster or slower.
@export_range(0.1, 10.0, 0.05, "or_greater") var power_multiplier := 1.0
## Speed limit going forward. The engine stops pushing above this.
@export_range(20.0, 500.0, 1.0, "or_greater", "suffix:km/h") var max_speed_kmh := 220.0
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

## ON = shifts gears for you. OFF = you shift with the Shift Up / Shift Down actions.
@export var automatic := true
## ON = pressing Brake while stopped switches to reverse by itself (automatic only).
@export var automatic_reverse := false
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
## How fast the wheels turn toward your input. Higher = sharper response.
@export_range(0.1, 20.0, 0.1) var steer_speed := 3.0
## How fast the wheels return to center when you let go.
@export_range(0.1, 20.0, 0.1) var steer_return_speed := 5.0
## Auto-steers into a slide to help you catch drifts. 0 = off, 1 = strong help.
@export_range(0.0, 2.0, 0.05) var countersteer_assist := 0.0
## Ignore tiny stick movements below this amount (fixes controller drift).
@export_range(0.0, 0.5, 0.01) var steering_deadzone := 0.05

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

# =========================================================
# GRIP AND DRIFTING
# =========================================================
@export_group("Grip and Drifting")

## Base tyre grip for every wheel. Higher = sticks to the road, lower = slides on ice.
@export_range(0.5, 50.0, 0.1) var friction_slip := 10.5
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

# =========================================================
# AERO
# =========================================================
@export_group("Aero")

## Air resistance. Higher = lower top speed and more slowing when coasting.
@export_range(0.0, 3.0, 0.01) var drag_coefficient := 0.35
## Pushes the car into the road as it goes faster. Higher = more grip at speed.
@export_range(0.0, 5.0, 0.01) var downforce_coefficient := 0.8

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
# TUNING / DEBUG
# =========================================================
@export_group("Tuning and Debug")

## ON = re-applies all Chassis, Engine and Suspension values every frame. Turn on, run the game, and edit values in the Remote tab of the Scene dock to tune live. Turn off for release.
@export var live_tuning := false
## Master switch for all debug output.
@export var debug_enabled := true
## Show the debug text overlay on screen.
@export var debug_on_screen := true
## Also print the debug text to the Output panel (can be very spammy).
@export var debug_in_console := false
## Seconds between debug updates.
@export_range(0.1, 5.0, 0.1, "suffix:s") var debug_interval := 0.5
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
var _pad_time := 0.0
var _pad_accel := 0.0
var _pad_speed_bonus := 0.0

# --- Race interface (set by race_manager.gd) ---
var is_player := true      # true keeps a lone test car drivable
var grid_position := 0
var can_race := true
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
var _boost_regen_timer := 0.0

var _debug_timer := 0.0
var _debug_canvas: CanvasLayer
var _debug_label_left: Label
var _debug_label_right: Label


func _ready() -> void:
    if auto_register_turn_actions:
        _ensure_action(action_turn_left, KEY_A, -1.0)
        _ensure_action(action_turn_right, KEY_D, 1.0)

    _collect_wheels()
    apply_settings()

    boost_amount = boost_capacity
    steering = 0.0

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


func _physics_process(delta: float) -> void:
    if live_tuning:
        apply_settings()

    _read_input()
    _update_speed(delta)
    _update_gearbox(delta)
    _compute_pedals()
    _update_steering(delta)
    _update_boost(delta)
    _update_drive()
    _update_brakes()
    _update_grip(delta)
    _apply_aero_and_stability()
    _update_lights()
    _update_pad_boost(delta)
    _update_debug_display(delta)


# ---------------------------------------------------------
# INPUT
# ---------------------------------------------------------

## Called by the race manager: false = hold on the grid, true = go.
func set_race_enabled(enabled: bool) -> void:
    can_race = enabled


func _read_input() -> void:
    if not can_race:             # holding on the grid
        _throttle = 0.0
        _brake_in = 0.0
        _handbrake = 1.0
        _steer_input = 0.0
        _boost_held = false
        return

    if not is_player:            # AI driver
        _throttle = ai_throttle
        _brake_in = ai_brake
        _handbrake = 0.0
        _steer_input = ai_steer
        _boost_held = false
        return

    _throttle = Input.get_action_strength(action_accelerate)
    _brake_in = Input.get_action_strength(action_brake)
    _handbrake = Input.get_action_strength(action_handbrake)

    _steer_input = Input.get_axis(action_turn_right, action_turn_left)

    if absf(_steer_input) < steering_deadzone:
        _steer_input = 0.0

    _boost_held = Input.is_action_pressed(action_boost)

    if action_toggle_debug != &"" and InputMap.has_action(action_toggle_debug):
        if Input.is_action_just_pressed(action_toggle_debug):
            debug_enabled = not debug_enabled
            _debug_timer = 0.0


func _ensure_action(action: StringName, key: Key, axis_value: float) -> void:
    if InputMap.has_action(action):
        return

    InputMap.add_action(action, 0.2)

    var key_event := InputEventKey.new()
    key_event.physical_keycode = key
    InputMap.action_add_event(action, key_event)

    var joy_event := InputEventJoypadMotion.new()
    joy_event.axis = JOY_AXIS_LEFT_X
    joy_event.axis_value = axis_value
    InputMap.action_add_event(action, joy_event)


# ---------------------------------------------------------
# WHEELS
# ---------------------------------------------------------

func _collect_wheels() -> void:
    _wheels.clear()
    _front.clear()
    _rear.clear()

    for child in get_children():
        if child is VehicleWheel3D:
            var wheel := child as VehicleWheel3D
            _wheels.append(wheel)

            if wheel.use_as_steering:
                _front.append(wheel)
            else:
                _rear.append(wheel)

    if _wheels.is_empty():
        push_warning("CarController: no VehicleWheel3D direct children found.")

    if _front.is_empty():
        push_warning("CarController: no steering wheels found. Tick 'Use As Steering' on the front wheels.")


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
# GEARBOX
# ---------------------------------------------------------

func _set_gear(new_gear: int) -> void:
    if new_gear == gear:
        return

    gear = new_gear
    _shift_timer = shift_time
    gear_changed.emit(gear)


func _update_gearbox(delta: float) -> void:
    _shift_timer = maxf(_shift_timer - delta, 0.0)

    if automatic:
        if gear >= 1 and _shift_timer <= 0.0:
            if rpm > auto_upshift_rpm and gear < gear_ratios.size():
                _set_gear(gear + 1)
            elif rpm < auto_downshift_rpm and gear > 1:
                _set_gear(gear - 1)

    else:
        if Input.is_action_just_pressed(action_shift_up):
            if gear == -1:
                if absf(forward_speed) < 2.0:
                    _set_gear(1)
            elif gear < gear_ratios.size():
                _set_gear(gear + 1)

        elif Input.is_action_just_pressed(action_shift_down):
            if gear > 1:
                _set_gear(gear - 1)
            elif gear == 1 and absf(forward_speed) < 2.0:
                _set_gear(-1)


func _compute_pedals() -> void:
    if automatic and automatic_reverse:
        if gear == -1 and _throttle > 0.05:
            if absf(forward_speed) < 1.0:
                _set_gear(1)

        elif gear >= 1:
            if _brake_in > 0.05 and _throttle < 0.05:
                if absf(forward_speed) < 0.2:
                    _set_gear(-1)

    _drive = _throttle
    _brake_cmd = _brake_in

    if _shift_timer > 0.0:
        _drive = 0.0


# ---------------------------------------------------------
# STEERING
# ---------------------------------------------------------

func _update_steering(delta: float) -> void:
    var speed_factor := clampf(
        absf(forward_speed) * 3.6 / maxf(steer_reduce_speed_kmh, 1.0),
        0.0,
        1.0
    )

    speed_factor = pow(speed_factor, steer_curve)

    var max_angle := deg_to_rad(
        lerpf(
            max_steer_angle_low_speed,
            max_steer_angle_high_speed,
            speed_factor
        )
    )

    var target := _steer_input * max_angle

    if countersteer_assist > 0.0 and absf(forward_speed) > 3.0:
        var lateral_speed := linear_velocity.dot(global_basis.x)
        var slip_angle := atan2(lateral_speed, absf(forward_speed))
        target -= slip_angle * countersteer_assist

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

    if current_rpm < peak_torque_rpm:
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

    for wheel in _front:
        wheel.brake = front_brake

        if wheel.use_as_traction:
            wheel.brake += engine_brake

    for wheel in _rear:
        wheel.brake = rear_brake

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

    var rear_multiplier := (
        rear_grip_multiplier
        * lerpf(1.0, handbrake_rear_grip, _hb_factor)
        * (1.0 - power_oversteer * _drive)
    )

    for wheel in _front:
        wheel.wheel_friction_slip = friction_slip * front_grip_multiplier

    for wheel in _rear:
        wheel.wheel_friction_slip = friction_slip * rear_multiplier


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
# AERODYNAMICS AND STABILITY
# ---------------------------------------------------------

func _apply_aero_and_stability() -> void:
    if speed_ms > 0.5:
        var speed_squared := speed_ms * speed_ms

        apply_central_force(
            -linear_velocity.normalized() * drag_coefficient * speed_squared
        )

        apply_central_force(
            -global_basis.y * downforce_coefficient * speed_squared
        )

    var grounded := false

    for wheel in _wheels:
        if wheel.is_in_contact():
            grounded = true
            break

    angular_damp = angular_damping_ground if grounded else angular_damping_air

    if grounded and yaw_stability > 0.0:
        var strength := yaw_stability * mass_kg * (1.0 - _hb_factor)

        apply_torque(
            -global_basis.y * global_basis.y.dot(angular_velocity) * strength
        )


# ---------------------------------------------------------
# LIGHTS AND HUD
# ---------------------------------------------------------

func _update_lights() -> void:
    if brake_lights:
        brake_lights.visible = _brake_cmd > 0.05 or _handbrake > 0.05


## One-line summary of speed, gear, rpm and boost. Handy for a simple HUD label.
func get_debug_text() -> String:
    var gear_text := "R" if gear == -1 else str(gear)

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

    if debug_on_screen:
        if _debug_canvas == null:
            _create_debug_overlay()

        if _debug_label_left and _debug_label_right:
            _set_debug_labels_visible(true)
            _debug_label_left.text = _build_debug_left()
            _debug_label_right.text = _build_debug_right()
    else:
        _set_debug_labels_visible(false)

    if debug_in_console:
        print(_build_debug_left() + "\n" + _build_debug_right())


func _set_debug_labels_visible(value: bool) -> void:
    if _debug_label_left:
        _debug_label_left.visible = value

    if _debug_label_right:
        _debug_label_right.visible = value


func _build_debug_left() -> String:
    var gear_text := "R" if gear == -1 else str(gear)

    var local_velocity := global_basis.inverse() * linear_velocity
    var lateral_speed := linear_velocity.dot(global_basis.x)

    var grounded_wheels := 0

    for wheel in _wheels:
        if wheel.is_in_contact():
            grounded_wheels += 1

    var text := ""

    text += "========== VEHICLE ==========\n"
    text += "Vehicle: %s\n" % name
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

    text += "\n========== STABILITY ==========\n"
    text += "Yaw Stability: %.2f\n" % yaw_stability
    text += "Countersteer: %.2f\n" % countersteer_assist
    text += "Handbrake Grip: %.2f\n" % _hb_factor
    text += "Angular Damping: %.2f\n" % angular_damp

    text += "\nGrounded Wheels: %d / %d\n" % [grounded_wheels, _wheels.size()]

    return text


func _build_debug_right() -> String:
    var text := ""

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
