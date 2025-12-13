extends CharacterBody2D

# =============================================================================
# GODOT 4.5 CHARACTER CONTROLLER
# Features: Evolution System, Combat, Movement, Abilities
# =============================================================================

# --- SOUNDS ---
const HURT_SOUND = preload("uid://cj442b78hklgb")
const JUMP_SOUND = preload("uid://ddbn1yljyks5l")
const MELEE_SWING_SOUND = preload("uid://sp8gcwbm7l65")

# =============================================================================
# EVOLUTION SYSTEM
# =============================================================================
@export_category("Evolution")
@export var evolution_level: int = 1 # Starts at 1, max 3

# Ability unlock flags (unlocked as you level up)
var has_dash_ability: bool = false
var has_block_ability: bool = false 
var has_special_ability: bool = false

# =============================================================================
# HEALTH & DAMAGE
# =============================================================================
@export_category("Health")
@export var max_health: float = 100.0
var current_health: float = 100.0
var is_dead: bool = false
var invincibility_timer: float = 0.0
const INVINCIBILITY_DURATION: float = 1.0

# =============================================================================
# MOVEMENT
# =============================================================================
@export_category("Movement")
@export var speed: float = 220.0
@export var acceleration: float = 2500.0 
@export var friction: float = 1800.0  
@export var gravity: float = 1600.0
@export var terminal_velocity: float = 2000.0 

# =============================================================================
# JUMP SETTINGS
# =============================================================================
@export_category("Jump")
@export var jump_force: float = -400.0
@export var max_jumps: int = 2
@export var jump_cut_height: float = 0.5 
@export var coyote_time: float = 0.1     
@export var jump_buffer_time: float = 0.1 

var jumps_remaining: int = 0
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0

# =============================================================================
# DASH SETTINGS
# =============================================================================
@export_category("Dash")
@export var dash_speed: float = 700.0
@export var dash_duration: float = 0.2
@export var dash_cooldown: float = 0.5

var is_dashing: bool = false
var can_dash: bool = true   
var dash_timer: float = 0.0
var dash_cooldown_timer: float = 0.0

# =============================================================================
# COMBAT SETTINGS
# =============================================================================
@export_category("Combat")
@export var attack_damage: float = 10.0
@export var attack_duration: float = 0.3
@export var attack_cooldown: float = 0.35
@export var attack_knockback: float = 200.0
@export var pogo_force: float = -500.0 

var is_attacking: bool = false
var can_attack: bool = true
var is_blocking: bool = false 
var attack_timer: float = 0.0
var attack_cooldown_timer: float = 0.0

# =============================================================================
# NODES
# =============================================================================
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_area: Area2D = $AttackArea2D

const CAN_KURE_1 = preload("uid://dijy7ra5ke0s6")
const CAN_KURE_2 = preload("uid://b0lhkkfm4apv4")
const CAN_KURE_3 = preload("uid://cjnm4lgj1g5by")
const CAN_KURE_4 = preload("uid://db6ikb1g2084j")
const CAN_KURE_5 = preload("uid://dyaq4pylipgya")
const CAN_KURE_6 = preload("uid://bmyh7aoi3u8lr")
@onready var health_icon: Sprite2D = $Camera2D/IGUI/HealthIcon

# =============================================================================
# ONE-WAY PLATFORM
# =============================================================================
var last_down_press_time: float = 0.0 
const DOUBLE_TAP_TIME: float = 0.25 

# =============================================================================
# INITIALIZATION
# =============================================================================
func _ready() -> void:
	add_to_group("player")
	current_health = max_health
	
	_update_health_ui()
	
	# Setup attack area
	if attack_area: 
		attack_area.monitoring = false
		if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
			attack_area.body_entered.connect(_on_attack_area_body_entered)

# =============================================================================
# MAIN PHYSICS LOOP
# =============================================================================
func _physics_process(delta: float) -> void:
	if is_dead: 
		return

	_handle_timers(delta)
	_handle_invincibility_visuals(delta)
	
	# Priority 1: Dashing (overrides everything)
	if is_dashing:
		_process_dash(delta)
		return 
	
	# Priority 2: Blocking (stops other actions)
	if _handle_blocking(delta):
		return
	
	# Priority 3: Normal gameplay
	_handle_dash_input()
	_handle_attack_input()
	_apply_gravity(delta)
	_handle_movement(delta)
	_handle_one_way_platforms()
	_handle_jump(delta)
	
	move_and_slide()
	_update_animation()

# =============================================================================
# EVOLUTION & ABILITY UNLOCK
# =============================================================================
func unlock_ability(ability_name: String) -> void:
	print("🎯 Unlocking Ability: ", ability_name)
	
	# Unlock the specific ability
	match ability_name.to_lower():
		"block":
			has_block_ability = true
			print("✅ Block ability unlocked!")
		"dash":
			has_dash_ability = true
			print("✅ Dash ability unlocked!")
		"special":
			has_special_ability = true
			print("✅ Special ability unlocked!")
		_:
			push_warning("Unknown ability: " + ability_name)
	
	# Level up visual appearance (Max level 3)
	if evolution_level < 3:
		evolution_level += 1
		print("⭐ Character Evolved to Level: ", evolution_level)

func gain_skill_point() -> void:
	"""Called by interactable skill nodes - automatically unlocks next ability"""
	if evolution_level >= 3:
		print("⚠️ Already at max evolution level!")
		return
	
	evolution_level += 1
	print("⭐ SKILL POINT GAINED! Evolution Level: ", evolution_level)
	
	# Unlock abilities based on level progression
	match evolution_level:
		2:
			has_block_ability = true
			print("✅ NEW ABILITY: Block (Hold Block Button)")
		3:
			has_dash_ability = true
			print("✅ NEW ABILITY: Dash (Press Dash Button)")
	
	# Optional: Heal player on pickup
	heal(max_health)
	print("❤️ Fully Healed!")

func gain_evolution_level() -> void:
	"""Directly increase evolution level (alternative to unlock_ability)"""
	if evolution_level < 3:
		evolution_level += 1
		print("⭐ Evolution Level: ", evolution_level)

# =============================================================================
# ANIMATION SYSTEM
# =============================================================================
func get_evolved_anim_name(base_name: String) -> String:
	"""Find the correct animation based on evolution level"""
	var target_anim: String = base_name + "_" + str(evolution_level)
	
	# Special Case: "run" becomes "walk_2", "walk_3"
	if base_name == "run":
		var walk_name: String = "walk_" + str(evolution_level)
		if animated_sprite.sprite_frames.has_animation(walk_name):
			return walk_name
		# Level 1 uses "run" if no "walk_1" exists
		if evolution_level == 1 and animated_sprite.sprite_frames.has_animation("run"):
			return "run"
	
	# Check if evolved animation exists
	if animated_sprite.sprite_frames.has_animation(target_anim):
		return target_anim
	
	# Fallback to level 1 version
	var fallback: String = base_name + "_1"
	if animated_sprite.sprite_frames.has_animation(fallback):
		return fallback
	
	# Final fallback: return base name
	return base_name

func _update_animation() -> void:
	"""Update character animation based on state and evolution level"""
	# Don't interrupt attack animation
	if is_attacking: 
		return 
	
	# Flip sprite based on movement direction
	var input_axis: float = Input.get_axis("left", "right")
	if input_axis > 0: 
		animated_sprite.flip_h = false
	elif input_axis < 0: 
		animated_sprite.flip_h = true
	
	# Block Animation
	if is_blocking:
		if animated_sprite.sprite_frames.has_animation("block"):
			animated_sprite.play("block")
		else:
			animated_sprite.stop()
		return
	
	# Dash Animation
	if is_dashing:
		if animated_sprite.sprite_frames.has_animation("dash"):
			animated_sprite.play("dash")
		return

	# Jump/Air Animation
	if not is_on_floor():
		animated_sprite.play(get_evolved_anim_name("jump"))
		return

	# Ground Animations
	if input_axis != 0:
		# Running/Walking
		animated_sprite.play(get_evolved_anim_name("run"))
	else:
		# Idle
		animated_sprite.play(get_evolved_anim_name("idle"))

# =============================================================================
# BLOCKING
# =============================================================================
func _handle_blocking(delta: float) -> bool:
	"""Returns true if blocking (stops other actions)"""
	if has_block_ability and Input.is_action_pressed("block") and is_on_floor():
		is_blocking = true
		velocity.x = move_toward(velocity.x, 0, friction * delta)
		_apply_gravity(delta)
		move_and_slide()
		_update_animation()
		return true
	else:
		is_blocking = false
		return false

# =============================================================================
# DASH
# =============================================================================
func _handle_dash_input() -> void:
	if Input.is_action_just_pressed("dash") and can_dash and has_dash_ability:
		_start_dash()

func _start_dash() -> void:
	is_dashing = true
	can_dash = false
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	
	# Determine dash direction
	var input_x: float = Input.get_axis("left", "right")
	var dash_dir: Vector2 = Vector2.RIGHT
	
	if input_x != 0:
		dash_dir = Vector2(input_x, 0)
	else:
		dash_dir = Vector2.LEFT if animated_sprite.flip_h else Vector2.RIGHT
	
	velocity = dash_dir * dash_speed
	
	# Cancel attack if dashing
	if is_attacking: 
		_end_attack()

func _process_dash(delta: float) -> void:
	dash_timer -= delta
	if dash_timer <= 0:
		is_dashing = false
		velocity = Vector2.ZERO 
	move_and_slide()

# =============================================================================
# ATTACK
# =============================================================================
func _handle_attack_input() -> void:
	if Input.is_action_just_pressed("attack") and can_attack:
		_start_attack()

func _start_attack() -> void:
	is_attacking = true
	can_attack = false
	
	play_sound(MELEE_SWING_SOUND)
	
	# 1. Play the animation
	var anim_name = "attack_1"
	animated_sprite.play(anim_name)
	
	# 2. AUTO-CALCULATE DURATION
	# Get the exact length of the animation in seconds: (Frames / Speed)
	var anim_frames = animated_sprite.sprite_frames
	var frame_count = anim_frames.get_frame_count(anim_name)
	var fps = anim_frames.get_animation_speed(anim_name)
	
	# Calculate duration (default to 0.3 if something goes wrong)
	var real_anim_duration = 0.3
	if fps > 0:
		real_anim_duration = frame_count / fps
	
	# 3. Set timers to match the animation exactly
	attack_timer = real_anim_duration
	
	# Prevent attacking again until this animation finishes
	# (Using the calculated duration ensures you can't interrupt yourself)
	attack_cooldown_timer = real_anim_duration
	
	# Setup attack hitbox
	if attack_area: 
		attack_area.monitoring = true
		
		# Downward attack (pogo)
		if Input.is_action_pressed("down") and not is_on_floor():
			attack_area.position.y = 20 
			attack_area.scale.x = 1
		else:
			# Horizontal attack
			attack_area.position.y = 0 
			attack_area.scale.x = -1 if animated_sprite.flip_h else 1

	# Play evolved attack animation
	animated_sprite.play(get_evolved_anim_name("attack_1"))

func _end_attack() -> void:
	is_attacking = false
	if attack_area: 
		attack_area.monitoring = false
		attack_area.position.y = 0

func _on_attack_area_body_entered(body: Node2D) -> void:
	if body == self: 
		return
		
	if body.has_method("take_damage"):
		var knockback_dir: Vector2 = global_position.direction_to(body.global_position)
		body.take_damage(attack_damage, knockback_dir * attack_knockback)
		
		# Pogo bounce when attacking downward
		if Input.is_action_pressed("down") and not is_on_floor():
			velocity.y = pogo_force
			jumps_remaining = max_jumps 
			is_dashing = false

# =============================================================================
# HEALTH & DAMAGE
# =============================================================================
func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if is_dead or invincibility_timer > 0: 
		return
	
	# Block mechanic
	if is_blocking:
		var facing: int = -1 if animated_sprite.flip_h else 1
		if sign(knockback.x) != facing:
			print("🛡️ Blocked!")
			velocity = knockback * 0.5 
			move_and_slide()
			play_sound(MELEE_SWING_SOUND)
			return

	# Take damage
	current_health -= amount
	_update_health_ui()
	play_sound(HURT_SOUND)
	
	# Apply knockback
	if knockback != Vector2.ZERO:
		velocity = knockback
		is_dashing = false
	
	# Check death
	if current_health <= 0:
		die()
	else:
		# Invincibility frames
		invincibility_timer = INVINCIBILITY_DURATION
		
		# Flash effect
		var tween: Tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color.RED, 0.1)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)

func heal(amount: float) -> void:
	current_health = min(current_health + amount, max_health)
	print("❤️ Healed: +", amount, " HP")
	_update_health_ui()

func die() -> void:
	is_dead = true
	velocity = Vector2.ZERO
	
	# Play death animation
	if animated_sprite.sprite_frames.has_animation("die"):
		animated_sprite.play("die")
	
	# Disable collision
	set_collision_layer_value(1, false) 
	set_collision_mask_value(1, false)
	
	print("💀 Player Died")

# =============================================================================
# MOVEMENT
# =============================================================================
func _handle_movement(delta: float) -> void:
	var input_axis: float = Input.get_axis("left", "right")
	
	if input_axis != 0:
		velocity.x = move_toward(velocity.x, input_axis * speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
		velocity.y = min(velocity.y, terminal_velocity)

# =============================================================================
# JUMP
# =============================================================================
func _handle_jump(delta: float) -> void:
	# Jump buffer allows early jump press
	if jump_buffer_timer > 0:
		if is_on_floor() or coyote_timer > 0:
			_perform_jump()
		elif jumps_remaining > 0 and jumps_remaining < max_jumps: 
			_perform_jump()
	
	# Jump cut (release jump early for shorter jump)
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut_height

func _perform_jump() -> void:
	velocity.y = jump_force
	jump_buffer_timer = 0 
	coyote_timer = 0      
	jumps_remaining -= 1
	play_sound(JUMP_SOUND)

# =============================================================================
# ONE-WAY PLATFORMS
# =============================================================================
func _handle_one_way_platforms() -> void:
	"""Double-tap down to drop through one-way platforms"""
	if Input.is_action_just_pressed("down") and is_on_floor():
		var current_time: float = Time.get_ticks_msec() / 1000.0
		if current_time - last_down_press_time < DOUBLE_TAP_TIME:
			global_position += Vector2(0, 2)
			move_and_slide()
			last_down_press_time = 0.0 
		else:
			last_down_press_time = current_time

# =============================================================================
# TIMERS & UTILITY
# =============================================================================
func _handle_timers(delta: float) -> void:
	# Dash cooldown
	if not can_dash:
		dash_cooldown_timer -= delta
		if dash_cooldown_timer <= 0: 
			can_dash = true
	
	# Attack cooldown
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0: 
			can_attack = true
	
	# Attack duration
	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0: 
			_end_attack()
	
	# Coyote time (grace period after leaving ground)
	if is_on_floor():
		coyote_timer = coyote_time
		jumps_remaining = max_jumps
	else:
		coyote_timer -= delta
	
	# Jump buffer (early jump press)
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer -= delta

func _handle_invincibility_visuals(delta: float) -> void:
	"""Flashing effect during invincibility"""
	if invincibility_timer > 0:
		invincibility_timer -= delta
		animated_sprite.visible = int(invincibility_timer * 20) % 2 == 0
	else:
		animated_sprite.visible = true

# =============================================================================
# AUDIO
# =============================================================================
func play_sound(stream: AudioStream, volume_db: float = -10.0) -> void:
	if stream == null: 
		return
		
	var sfx_player: AudioStreamPlayer = AudioStreamPlayer.new()
	sfx_player.stream = stream
	sfx_player.volume_db = volume_db
	add_child(sfx_player)
	sfx_player.play()
	
	await sfx_player.finished
	sfx_player.queue_free()

# =============================================================================
# UI UPDATES
# =============================================================================
func _update_health_ui() -> void:
	if not health_icon:
		return

	# Check health ranges and set texture
	if current_health >= 100:
		health_icon.texture = CAN_KURE_1
	elif current_health >= 80:
		health_icon.texture = CAN_KURE_2
	elif current_health >= 60:
		health_icon.texture = CAN_KURE_3
	elif current_health >= 40:
		health_icon.texture = CAN_KURE_4
	elif current_health >= 20:
		health_icon.texture = CAN_KURE_5
	else:
		# Between 0 and 20 (or dead)
		health_icon.texture = CAN_KURE_6
