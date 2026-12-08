extends CharacterBody3D

@export var look_sensitivity : float = 0.006
@export var jump_velocity := 6.0
@export var auto_bhop := false


const HEADBOB_MOVE_AMOUNT = 0.06
const HEADBOB_FREQUENCY = 2.4
var headbob_time = 0.0

@onready var cam_base: Vector3 = $Camera3D.position
#Ground Movement Settings 
@export var walk_speed := 7.0 
@export var sprint_speed := 8.5
@export var ground_accel := 14.0
@export var ground_decel := 10.0
@export var ground_friction := 6.0

#Air Movement Settings
@export var air_cap := 0.85 #Can surf steeper ramps if this is higher, makes it easier to stick and bhop
@export var air_accel := 800.0 
@export var air_move_speed := 500.0 



var wish_dir := Vector3.ZERO

# --- Race interface (set by race_manager.gd) ---
var is_player := true      # true keeps a lone test runner controllable
var grid_position := 0
var can_race := true
# An AI runner writes its desired world-space direction here (length 0..1)
var ai_wish_dir := Vector3.ZERO
var speed_multiplier := 1.0
var _boost_timer := 0.0
var pitch := 0.0
const MAX_PITCH := deg_to_rad(89.0)

func set_race_enabled(enabled: bool) -> void:
    can_race = enabled
    if not enabled:
        velocity = Vector3(0.0, velocity.y, 0.0)

## Called by boost pads (same signature as the car).
func apply_boost(_accel: float, duration: float, _bonus: float = 0.0) -> void:
    speed_multiplier = 1.5
    _boost_timer = duration

func get_move_speed():
    var base := sprint_speed if (is_player and Input.is_action_pressed("sprint")) else walk_speed
    return base * speed_multiplier

func _ready():
    $Camera3D.current = is_player   # only the player's runner uses a camera
    for child in $pla_body.find_children("*", "VisualInstance3D"):
        child.set_layer_mask_value(1, false)
        child.set_layer_mask_value(2, true)

func clip_velocity(normal: Vector3, overbounce : float, _delta : float):
    var backoff := self.velocity.dot(normal) * overbounce 
    if backoff >= 0: return 
    var change := normal * backoff
    self.velocity -= change
    var adjust := self.velocity.dot(normal)
    if adjust < 0.0:
        self.velocity -= normal * adjust  

func _unhandled_input(event):
    if not is_player:
        return
    if event is InputEventMouseButton:
        Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
    elif event.is_action_pressed("ui_cancel"):
        Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)	
        
    if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
        if event is InputEventMouseMotion:
            rotate_y(-event.relative.x * look_sensitivity)
            pitch = clampf(pitch - event.relative.y * look_sensitivity, -MAX_PITCH, MAX_PITCH)
            $Camera3D.rotation.x = pitch

func _headbob_effect(delta):
    headbob_time += delta * self.velocity.length()
    $Camera3D.position = cam_base + Vector3(
        cos(headbob_time * HEADBOB_FREQUENCY * 0.5) * HEADBOB_MOVE_AMOUNT,
        sin(headbob_time * HEADBOB_FREQUENCY) * HEADBOB_MOVE_AMOUNT,
        0
    )
    
func _physics_process(delta):
    if _boost_timer > 0.0:
        _boost_timer -= delta
        if _boost_timer <= 0.0:
            speed_multiplier = 1.0

    var wants_jump := false
    if not can_race:
        wish_dir = Vector3.ZERO            # holding on the grid (gravity still applies)
    elif is_player:
        var input_dir = Input.get_vector("left","right","up","down").normalized()
        wish_dir = self.global_transform.basis * Vector3(-input_dir.x, 0., -input_dir.y)
        wants_jump = Input.is_action_just_pressed("jump") or (auto_bhop and Input.is_action_pressed("jump"))
    else:
        wish_dir = ai_wish_dir

    if is_on_floor():
        if wants_jump:
            self.velocity.y = jump_velocity
        _handle_ground_physics(delta)
    else: 
        _handle_air_physics(delta)
        
    move_and_slide()	


func _handle_ground_physics(delta): 
    var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)
    var add_speed_till_cap = get_move_speed() - cur_speed_in_wish_dir
    if add_speed_till_cap > 0:
        var accel_speed = ground_accel * delta * get_move_speed()
        accel_speed = min(accel_speed, add_speed_till_cap)
        self.velocity += accel_speed * wish_dir
    #Apply Friction
    var control = max(self.velocity.length(), ground_decel)
    var drop = control * ground_friction * delta
    var new_speed = max(self.velocity.length() - drop, 0.0)
    if self.velocity.length() > 0:
        new_speed /= self.velocity.length()
    self.velocity *= new_speed 
    
    _headbob_effect(delta)

func is_surface_too_steep(normal : Vector3):
    var max_slop_ang_dot = Vector3(0,1,0).rotated(Vector3(1.0,0,0), self.floor_max_angle).dot(Vector3(0,1,0))
    if normal.dot(Vector3(0,1,0)) < max_slop_ang_dot:
        return true
    return false

func _handle_air_physics(delta):
    self.velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity") * delta
    var cur_speed_in_wish_dir = self.velocity.dot(wish_dir) #Source/Quake esque air movement
    var capped_speed = min((air_move_speed * wish_dir).length(), air_cap)
    var add_speed_till_cap = capped_speed - cur_speed_in_wish_dir
    if add_speed_till_cap > 0:
        var accel_speed = air_accel * air_move_speed * delta
        accel_speed = min(accel_speed, add_speed_till_cap)
        self.velocity += accel_speed * wish_dir 
    
    if is_on_wall():
        if is_surface_too_steep(get_wall_normal()):
            self.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
        else:
            self.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
            clip_velocity(get_wall_normal(),1,delta)

func _process(delta):
    pass
