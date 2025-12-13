extends CharacterBody2D
#SOUNDSTUFF
const Hurt_Sound = preload("uid://cj442b78hklgb")
const JUMP_SOUND = preload("uid://ddbn1yljyks5l")
const MeleeSwing_Sound = preload("uid://sp8gcwbm7l65")

# --- Health & Damage Settings ---
@export_group("Health")
@export var max_health = 100.0
var current_health = 100.0
var is_dead = false
var invincibility_timer = 0.0
const INVINCIBILITY_DURATION = 1.0

@export_group("Movement")
@export var speed = 220.0
@export var acceleration = 2500.0 
@export var friction = 1800.0  
@export var gravity = 1600.0
@export var terminal_velocity = 2000.0 

# --- Jump Settings ---
@export_group("Jump")
@export var jump_force = -400.0
@export var max_jumps = 2
@export var jump_cut_height = 0.5 
@export var coyote_time = 0.1     
@export var jump_buffer_time = 0.1 

# --- Dash Settings ---
@export_group("Dash")
@export var dash_speed = 700.0
@export var dash_duration = 0.2
@export var dash_cooldown = 0.5

# --- Attack Settings ---
@export_group("Combat")
@export var attack_damage = 10.0
@export var attack_duration = 0.3
@export var attack_cooldown = 0.35
@export var attack_knockback = 200.0
@export var pogo_force = -500.0 

# --- Nodes ---
@onready var animated_sprite = $AnimatedSprite2D
@onready var attack_area = $AttackArea2D

# --- State Variables ---
var jumps_remaining = 0
var is_dashing = false
var can_dash = true
var is_attacking = false
var can_attack = true

# --- Timers (Code-based) ---
var coyote_timer = 0.0
var jump_buffer_timer = 0.0
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var attack_timer = 0.0
var attack_cooldown_timer = 0.0
var last_down_press_time = 0.0 
const DOUBLE_TAP_TIME = 0.25 

func _ready() -> void:
	add_to_group("player")
	current_health = max_health
	
	if attack_area: 
		attack_area.monitoring = false
		# Auto-connect signal if missing
		if not attack_area.body_entered.is_connected(_on_attack_area_2d_body_entered):
			attack_area.body_entered.connect(_on_attack_area_2d_body_entered)

func _physics_process(delta):
	if is_dead: return

	# Timer Updates
	_handle_timers(delta)
	
	# Invincibility Visuals
	if invincibility_timer > 0:
		invincibility_timer -= delta
		animated_sprite.visible = int(invincibility_timer * 20) % 2 == 0
	else:
		animated_sprite.visible = true
	
	# Dash Logic (Priority 1)
	if is_dashing:
		_process_dash(delta)
		return 
		
	# Input & State Management
	if Input.is_action_just_pressed("dash") and can_dash:
		_start_dash()
		return
		
	# Attack Logic
	if Input.is_action_just_pressed("attack") and can_attack:
		_start_attack()
		
	# Movement Logic
	_apply_gravity(delta)
	_handle_movement(delta)
	one_way_collision_down_movement()
	_handle_jump(delta)
	
	move_and_slide()
	
	# Visuals
	_update_animation()

# --- Health Mechanics ---

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if is_dead or invincibility_timer > 0:
		return
		
	current_health -= amount
	print("Player Hit! Health: ", current_health)
	
	play_sound(Hurt_Sound)
	
	if knockback != Vector2.ZERO:
		velocity = knockback
		is_dashing = false
		
	if current_health <= 0:
		die()
	else:
		invincibility_timer = INVINCIBILITY_DURATION
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color.RED, 0.1)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)

func apply_knockback(force: Vector2) -> void:
	if is_dead: return
	velocity = force
	is_dashing = false
	move_and_slide()

func die() -> void:
	is_dead = true
	print("Player Died")
	velocity = Vector2.ZERO
	if animated_sprite.sprite_frames.has_animation("die"):
		animated_sprite.play("die")
	
	set_collision_layer_value(1, false) 
	set_collision_mask_value(1, false)

# --- Core Mechanics ---

func _handle_timers(delta):
	# Cooldowns
	if not can_dash:
		dash_cooldown_timer -= delta
		if dash_cooldown_timer <= 0: can_dash = true
		
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0: can_attack = true
	
	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0: _end_attack()
	
	# Jump Helpers
	if is_on_floor():
		coyote_timer = coyote_time
		jumps_remaining = max_jumps
	else:
		coyote_timer -= delta
		
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer -= delta

func _apply_gravity(delta):
	if not is_on_floor():
		velocity.y += gravity * delta
		velocity.y = min(velocity.y, terminal_velocity) 

func _handle_movement(delta):
	var input_axis = Input.get_axis("left", "right")
	
	if input_axis != 0:
		velocity.x = move_toward(velocity.x, input_axis * speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)

func _handle_jump(delta):
	if jump_buffer_timer > 0:
		if is_on_floor() or coyote_timer > 0:
			_perform_jump()
		elif jumps_remaining > 0 and jumps_remaining < max_jumps: 
			_perform_jump()
			
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut_height

func _perform_jump():
	velocity.y = jump_force
	jump_buffer_timer = 0 
	coyote_timer = 0      
	jumps_remaining -= 1
	
	play_sound(JUMP_SOUND)
# --- Dash Logic ---

func _start_dash():
	is_dashing = true
	can_dash = false
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	
	var input_x = Input.get_axis("left", "right")
	var dash_dir = Vector2.RIGHT
	if input_x != 0:
		dash_dir = Vector2(input_x, 0)
	else:
		dash_dir = Vector2.LEFT if animated_sprite.flip_h else Vector2.RIGHT
		
	velocity = dash_dir * dash_speed
	
	if is_attacking: _end_attack() 

func _process_dash(delta):
	dash_timer -= delta
	if dash_timer <= 0:
		is_dashing = false
		velocity = Vector2.ZERO 

	move_and_slide() 

# --- Attack Logic ---

func _start_attack():
	is_attacking = true
	can_attack = false
	attack_timer = attack_duration
	attack_cooldown_timer = attack_cooldown
	
	play_sound(MeleeSwing_Sound)
	
	if attack_area: 
		attack_area.monitoring = true
		
		if Input.is_action_pressed("down") and not is_on_floor():
			attack_area.position.y = 20 
			attack_area.scale.x = 1
		else:
			attack_area.position.y = 0 
			attack_area.scale.x = -1 if animated_sprite.flip_h else 1

	if animated_sprite.sprite_frames.has_animation("attack"):
		animated_sprite.play("attack")

func _end_attack():
	is_attacking = false
	if attack_area: 
		attack_area.monitoring = false
		attack_area.position.y = 0 

# --- Visuals & Signals ---

func _update_animation():
	var input_axis = Input.get_axis("left", "right")
	if input_axis > 0: animated_sprite.flip_h = false
	elif input_axis < 0: animated_sprite.flip_h = true
	
	if is_attacking: return 
	
	if is_dashing:
		if animated_sprite.sprite_frames.has_animation("dash"):
			animated_sprite.play("dash")
		return

	if not is_on_floor():
		if animated_sprite.sprite_frames.has_animation("jump"):
			animated_sprite.play("jump")
		return

	if input_axis != 0:
		animated_sprite.play("run")
	else:
		animated_sprite.play("idle")

# --- FIXED COLLISION LOGIC ---
func _on_attack_area_2d_body_entered(body: Node2D) -> void:
	# 1. Do not hit yourself
	if body == self:
		return

	# 2. Only damage if the body has the take_damage method
	if body.has_method("take_damage"):
		var knockback_dir = global_position.direction_to(body.global_position)
		body.take_damage(attack_damage, knockback_dir * attack_knockback)
		
		# Pogo Logic
		if Input.is_action_pressed("down") and not is_on_floor():
			velocity.y = pogo_force
			jumps_remaining = max_jumps 
			is_dashing = false 


func one_way_collision_down_movement():
	if Input.is_action_just_pressed("down") and is_on_floor():
		var current_time = Time.get_ticks_msec() / 1000.0
		if current_time - last_down_press_time < DOUBLE_TAP_TIME:
			global_position += Vector2(0, 2)
			move_and_slide()
			last_down_press_time = 0.0 
		else:
			last_down_press_time = current_time

func play_sound(stream: AudioStream, volume_db: float = -10.0) -> void:
	if stream == null: return
	
	var sfx_player = AudioStreamPlayer.new()
	sfx_player.stream = stream
	
	sfx_player.volume_db = volume_db
	
	add_child(sfx_player)
	sfx_player.play()
	
	await sfx_player.finished
	sfx_player.queue_free()
