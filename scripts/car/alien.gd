
extends VehicleBody3D

signal gear_changed(new_gear: int)
signal boost_changed(amount: float, capacity: float)

enum Drivetrain { RWD, FWD, AWD }

@export_group("Input Actions")
@export var action_accelerate: StringName = &"Accelerate"
@export var action_brake: StringName = &"Brake"
@export var action_handbrake: StringName = &"Handbrake"
@export var action_shift_up: StringName = &"ShiftUp"
@export var action_shift_down: StringName = &"ShiftDown"
@export var action_boost: StringName = &"Boost"
@export var action_turn_left: StringName = &"TurnLeft"
@export var action_turn_right: StringName = &"TurnRight"
@export var auto_register_turn_actions := true

@export_group("Chassis")
@export var mass_kg := 1000.0
@export var center_of_mass_offset := Vector3(0.0, -0.3, 0.0)
@export var linear_damping := 0.0
@export var angular_damping_ground := 0.5
@export var angular_damping_air := 2.0
@export_range(0.0, 3.0, 0.05) var yaw_stability := 0.0
@export var brake_lights: Node3D

@export_group("Engine")
@export var drivetrain: Drivetrain = Drivetrain.RWD
@export var peak_torque_nm := 250.0
@export var idle_rpm := 900.0
@export var peak_torque_rpm := 4500.0
@export var max_rpm := 7000.0
@export_range(0.0, 1.0, 0.01) var low_end_torque := 0.55
@export_range(0.0, 1.0, 0.01) var high_end_torque := 0.6
@export var drivetrain_efficiency := 0.85
@export var power_multiplier := 1.0
@export var max_speed_kmh := 220.0
@export var reverse_max_speed_kmh := 50.0
@export var rpm_smoothing := 12.0
@export var engine_brake_force := 3.0

@export_group("Gearbox")
@export var automatic := true
@export var automatic_reverse := false
@export var gear_ratios: Array[float] = [3.4, 2.3, 1.65, 1.25, 1.0, 0.82]
@export var reverse_ratio := 3.2
@export var final_drive := 3.5
@export var shift_time := 0.2
@export var auto_upshift_rpm := 6200.0
@export var auto_downshift_rpm := 2800.0

@export_group("Steering")
@export_range(1.0, 60.0, 0.5) var max_steer_angle_low_speed := 32.0
@export_range(1.0, 60.0, 0.5) var max_steer_angle_high_speed := 8.0
@export var steer_reduce_speed_kmh := 160.0
@export_range(0.2, 3.0, 0.05) var steer_curve := 1.0
@export var steer_speed := 3.0
@export var steer_return_speed := 5.0
@export_range(0.0, 2.0, 0.05) var countersteer_assist := 0.0
@export_range(0.0, 0.5, 0.01) var steering_deadzone := 0.05

@export_group("Brakes")
@export var brake_force := 40.0
@export_range(0.0, 1.0, 0.01) var brake_bias := 0.6
@export var handbrake_force := 60.0

@export_group("Grip and Drifting")
@export var friction_slip := 10.5
@export_range(0.1, 3.0, 0.01) var front_grip_multiplier := 1.0
@export_range(0.1, 3.0, 0.01) var rear_grip_multiplier := 1.0
@export_range(0.0, 1.0, 0.01) var handbrake_rear_grip := 0.35
@export var handbrake_grip_response := 8.0
@export_range(0.0, 0.8, 0.01) var power_oversteer := 0.1
@export var traction_control := true
@export_range(0.0, 1.0, 0.01) var traction_control_threshold := 0.6
@export_range(0.0, 1.0, 0.01) var traction_control_strength := 0.7

@export_group("Suspension")
@export var rest_length := 0.15
@export var suspension_travel := 0.2
@export var stiffness_front := 45.0
@export var stiffness_rear := 45.0
@export var suspension_max_force := 6000.0
@export var damping_compression := 0.83
@export var damping_relaxation := 0.88
@export_range(0.0, 1.0, 0.01) var roll_influence_front := 0.1
@export_range(0.0, 1.0, 0.01) var roll_influence_rear := 0.1

@export_group("Aero")
@export var drag_coefficient := 0.35
@export var downforce_coefficient := 0.8

@export_group("Boost")
@export var boost_enabled := true
@export var boost_capacity := 100.0
@export var boost_drain_per_sec := 30.0
@export var boost_regen_per_sec := 10.0
@export var boost_regen_delay := 1.5
@export var boost_min_to_start := 15.0
@export var boost_power_multiplier := 1.6
@export var boost_extra_force := 3000.0
@export var boost_speed_bonus_kmh := 40.0

@export_group("Debug")
@export var debug_enabled := true
@export var debug_on_screen := true
@export var debug_in_console := true
@export_range(0.1, 5.0, 0.1) var debug_interval := 0.5
@export var debug_font_size := 13

# Public state for HUDs.
var gear := 1
var rpm := 0.0
var speed_ms := 0.0
var speed_kmh := 0.0
var forward_speed := 0.0
var boost_amount := 0.0
var is_boosting := false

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

# Debug variables.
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


func apply_settings() -> void:
    mass = mass_kg
    center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
    center_of_mass = center_of_mass_offset
    linear_damp = linear_damping
    angular_damp = angular_damping_ground

    _traction.clear()

    for w in _wheels:
        var is_front := _front.has(w)

        w.wheel_rest_length = rest_length
        w.suspension_travel = suspension_travel
        w.suspension_stiffness = stiffness_front if is_front else stiffness_rear
        w.suspension_max_force = suspension_max_force
        w.damping_compression = damping_compression
        w.damping_relaxation = damping_relaxation
        w.wheel_roll_influence = roll_influence_front if is_front else roll_influence_rear
        w.wheel_friction_slip = friction_slip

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

    _update_debug_display(delta)


# ---------------------------------------------------------
# INPUT
# ---------------------------------------------------------

func _read_input() -> void:
    _throttle = Input.get_action_strength(action_accelerate)
    _brake_in = Input.get_action_strength(action_brake)
    _handbrake = Input.get_action_strength(action_handbrake)

    _steer_input = Input.get_axis(action_turn_right, action_turn_left)

    if absf(_steer_input) < steering_deadzone:
        _steer_input = 0.0

    _boost_held = Input.is_action_pressed(action_boost)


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
        push_warning("CarController: no steering wheels found.")


# ---------------------------------------------------------
# SPEED AND RPM
# Vehicle's visible forward direction is local +Z.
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
        wheel.wheel_friction_slip = (
            friction_slip * front_grip_multiplier
        )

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
        boost_amount = maxf(
            boost_amount - boost_drain_per_sec * delta,
            0.0
        )

        _boost_regen_timer = boost_regen_delay

    else:
        _boost_regen_timer = maxf(
            _boost_regen_timer - delta,
            0.0
        )

        if _boost_regen_timer <= 0.0:
            boost_amount = minf(
                boost_amount + boost_regen_per_sec * delta,
                boost_capacity
            )

    if not is_equal_approx(previous_amount, boost_amount):
        boost_changed.emit(boost_amount, boost_capacity)


# ---------------------------------------------------------
# AERODYNAMICS AND STABILITY
# ---------------------------------------------------------

func _apply_aero_and_stability() -> void:
    if speed_ms > 0.5:
        var speed_squared := speed_ms * speed_ms

        apply_central_force(
            -linear_velocity.normalized()
            * drag_coefficient
            * speed_squared
        )

        apply_central_force(
            -global_basis.y
            * downforce_coefficient
            * speed_squared
        )

    var grounded := false

    for wheel in _wheels:
        if wheel.is_in_contact():
            grounded = true
            break

    angular_damp = (
        angular_damping_ground
        if grounded
        else angular_damping_air
    )

    if grounded and yaw_stability > 0.0:
        var strength := (
            yaw_stability
            * mass_kg
            * (1.0 - _hb_factor)
        )

        apply_torque(
            -global_basis.y
            * global_basis.y.dot(angular_velocity)
            * strength
        )


# ---------------------------------------------------------
# LIGHTS AND HUD
# ---------------------------------------------------------

func _update_lights() -> void:
    if brake_lights:
        brake_lights.visible = (
            _brake_cmd > 0.05
            or _handbrake > 0.05
        )


func get_debug_text() -> String:
    var gear_text := "R" if gear == -1 else str(gear)

    return "%d km/h | Gear %s | %d rpm | Boost %d%%" % [
        int(speed_kmh),
        gear_text,
        int(rpm),
        int(100.0 * boost_amount / maxf(boost_capacity, 0.01))
    ]


# ---------------------------------------------------------
# DEBUG OVERLAY CREATION
# ---------------------------------------------------------

func _create_debug_overlay() -> void:
    if not debug_enabled or not debug_on_screen:
        return

    _debug_canvas = CanvasLayer.new()
    _debug_canvas.name = "VehicleDebugCanvas"
    _debug_canvas.layer = 100
    add_child(_debug_canvas)

    # LEFT COLUMN
    _debug_label_left = Label.new()
    _debug_label_left.name = "VehicleDebugLeft"

    _debug_label_left.anchor_left = 0.0
    _debug_label_left.anchor_right = 0.5
    _debug_label_left.anchor_top = 0.0
    _debug_label_left.anchor_bottom = 1.0

    _debug_label_left.offset_left = 15.0
    _debug_label_left.offset_right = -10.0
    _debug_label_left.offset_top = 15.0
    _debug_label_left.offset_bottom = -15.0

    # RIGHT COLUMN
    _debug_label_right = Label.new()
    _debug_label_right.name = "VehicleDebugRight"

    _debug_label_right.anchor_left = 0.5
    _debug_label_right.anchor_right = 1.0
    _debug_label_right.anchor_top = 0.0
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

    _debug_canvas.add_child(_debug_label_left)
    _debug_canvas.add_child(_debug_label_right)


# ---------------------------------------------------------
# DEBUG UPDATE
# ---------------------------------------------------------

func _update_debug_display(delta: float) -> void:
    if not debug_enabled:
        if _debug_label_left:
            _debug_label_left.visible = false

        if _debug_label_right:
            _debug_label_right.visible = false

        return

    _debug_timer -= delta

    if _debug_timer > 0.0:
        return

    _debug_timer = debug_interval

    if debug_on_screen:
        if _debug_canvas == null:
            _create_debug_overlay()

        if _debug_label_left and _debug_label_right:
            _debug_label_left.visible = true
            _debug_label_right.visible = true

            _debug_label_left.text = _build_debug_left()
            _debug_label_right.text = _build_debug_right()

    else:
        if _debug_label_left:
            _debug_label_left.visible = false

        if _debug_label_right:
            _debug_label_right.visible = false

    if debug_in_console:
        print(_build_debug_left() + "\n" + _build_debug_right())


# ---------------------------------------------------------
# LEFT COLUMN DEBUG
# ---------------------------------------------------------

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
    text += "Boost: %.1f / %.1f\n" % [
        boost_amount,
        boost_capacity
    ]

    text += "\n========== STABILITY ==========\n"
    text += "Yaw Stability: %.2f\n" % yaw_stability
    text += "Countersteer: %.2f\n" % countersteer_assist
    text += "Handbrake Grip: %.2f\n" % _hb_factor
    text += "Angular Damping: %.2f\n" % angular_damp

    text += "\nGrounded Wheels: %d / %d\n" % [
        grounded_wheels,
        _wheels.size()
    ]

    return text


# ---------------------------------------------------------
# RIGHT COLUMN DEBUG
# ---------------------------------------------------------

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
