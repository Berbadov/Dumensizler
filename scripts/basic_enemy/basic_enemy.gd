extends CharacterBody2D

const GOT_HURT = preload("uid://di8riydw8m1p")
const SKELETON_STEP = preload("uid://bg0y8iqjw8wei")
const SWING = preload("uid://d0bvvmvg38huh")

# --- Health Settings ---
@export_group("Health")
@export var max_health = 30.0
var current_health = 30.0
var is_dead = false
var invincibility_timer = 0.0
const INVINCIBILITY_DURATION = 0.5

# --- Movement Settings ---
@export_group("Movement")
@export var walk_speed = 60.0
@export var gravity = 1600.0
@export var terminal_velocity = 2000.0
@export var patrol_distance = 150.0

# --- Combat Settings ---
@export_group("Combat")
@export var attack_damage = 15.0
@export var attack_range = 40.0
@export var attack_cooldown = 2.0
@export var attack_duration = 1.2
@export var attack_windup = 0.5
@export var detection_range = 300.0

# --- Nodes ---
@onready var animated_sprite = $AnimatedSprite2D
@onready var attack_area = $AttackArea2D
@onready var floor_raycast = $FloorRaycast
@onready var wall_raycast = $WallRaycast

# --- State Variables ---
var target_player = null
var is_attacking = false
var can_attack = true
var attack_cooldown_timer = 0.0
var attack_timer = 0.0
var attack_windup_timer = 0.0
var hitbox_active = false
var is_dying = false
var has_dealt_damage = false  # NEW: Track if damage was dealt this attack

# --- Footstep Variables ---
var step_timer = 1
const STEP_INTERVAL = 2 # Changed to 0.6 for fewer steps (slower pace)
const STEP_HEARING_DISTANCE = 500.0 # Only play sound if player is within 500 pixels

# --- Patrol Variables ---
var patrol_direction = 1
var patrol_start_position = Vector2.ZERO

# --- Stuck Detection ---
var last_position = Vector2.ZERO
var stuck_timer = 0.0
var stuck_check_interval = 1.0
const STUCK_THRESHOLD = 5.0  # If moved less than 5 pixels in 1 second

func _ready() -> void:
	add_to_group("enemy")
	current_health = max_health
	patrol_start_position = global_position
	last_position = global_position
	
	# Setup floor detection raycast
	if not floor_raycast:
		floor_raycast = RayCast2D.new()
		add_child(floor_raycast)
		floor_raycast.enabled = true
		floor_raycast.exclude_parent = true
		floor_raycast.collision_mask = 1  # Only detect layer 1 (world)
	floor_raycast.position = Vector2(0, 10)
	floor_raycast.target_position = Vector2(35, 35)  # Diagonal check ahead
	
	# Setup wall detection raycast
	if not wall_raycast:
		wall_raycast = RayCast2D.new()
		add_child(wall_raycast)
		wall_raycast.enabled = true
		wall_raycast.exclude_parent = true
		wall_raycast.collision_mask = 1
	wall_raycast.position = Vector2(0, 0)
	wall_raycast.target_position = Vector2(35, 0)
	
	# Setup attack area
	if attack_area:
		attack_area.monitoring = false
		if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
			attack_area.body_entered.connect(_on_attack_area_body_entered)
	
	# Make sure die animation doesn't loop
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("die"):
		animated_sprite.sprite_frames.set_animation_loop("die", false)

func _physics_process(delta):
	if is_dead or is_dying:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	
	# Handle timers
	_handle_timers(delta)
	
	# --- FOOTSTEP LOGIC (UPDATED VOLUME) ---
	if is_on_floor() and abs(velocity.x) > 10 and not is_attacking:
		step_timer -= delta
		if step_timer <= 0:
			var players = get_tree().get_nodes_in_group("player")
			if players.size() > 0:
				var dist = global_position.distance_to(players[0].global_position)
				if dist < STEP_HEARING_DISTANCE:
					play_sound(SKELETON_STEP, -20.0)
			
			step_timer = STEP_INTERVAL
	else:
		step_timer = 0.0
		
	# Invincibility flash effect
	if invincibility_timer > 0:
		invincibility_timer -= delta
		animated_sprite.visible = int(invincibility_timer * 20) % 2 == 0
	else:
		animated_sprite.visible = true
	
	# Apply gravity
	if not is_on_floor():
		velocity.y += gravity * delta
		velocity.y = min(velocity.y, terminal_velocity)
	else:
		velocity.y = 0  # Reset Y velocity on floor
	
	# Check for player in range
	_check_for_player()
	
	# AI Behavior
	if is_attacking:
		velocity.x = 0
	elif target_player and not is_dead:
		_move_toward_player()
	else:
		_patrol()
		_check_if_stuck(delta) 
	
	move_and_slide()
	
	# Handle wall collision
	if is_on_wall() and not is_attacking:
		patrol_direction *= -1
		animated_sprite.flip_h = patrol_direction < 0
	
	_update_animation()

# --- Timer Management ---
func _handle_timers(delta):
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0:
			can_attack = true
	
	if is_attacking:
		attack_timer -= delta
		
		if attack_windup_timer > 0:
			attack_windup_timer -= delta
			if attack_windup_timer <= 0 and not hitbox_active:
				_activate_hitbox()
		
		if attack_timer <= 0:
			_end_attack()

# --- Stuck Detection ---
func _check_if_stuck(delta):
	stuck_timer += delta
	
	if stuck_timer >= stuck_check_interval:
		var distance_moved = global_position.distance_to(last_position)
		
		if distance_moved < STUCK_THRESHOLD:
			# We're stuck! Force turn around
			patrol_direction *= -1
			animated_sprite.flip_h = patrol_direction < 0
			# Small push away from potential obstaclea
			velocity.x = patrol_direction * walk_speed * 1.5
		
		last_position = global_position
		stuck_timer = 0.0

# --- Player Detection ---
func _check_for_player():
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		var player = players[0]
		var distance = global_position.distance_to(player.global_position)
		
		if distance <= detection_range:
			target_player = player
		elif distance > detection_range * 1.5:
			target_player = null

# --- Patrol Behavior ---
func _patrol():
	if not is_on_floor():
		velocity.x = 0
		return
	
	# Update raycast directions
	if floor_raycast:
		floor_raycast.target_position = Vector2(35 * patrol_direction, 35)
		floor_raycast.force_raycast_update()
	
	if wall_raycast:
		wall_raycast.target_position = Vector2(35 * patrol_direction, 0)
		wall_raycast.force_raycast_update()
	
	var should_turn = false
	
	# Check for ledge
	if floor_raycast and not floor_raycast.is_colliding():
		should_turn = true
	
	# Check for wall
	if wall_raycast and wall_raycast.is_colliding():
		should_turn = true
	
	# Check patrol distance
	var distance_from_start = abs(global_position.x - patrol_start_position.x)
	if distance_from_start > patrol_distance:
		should_turn = true
	
	if should_turn:
		patrol_direction *= -1
		animated_sprite.flip_h = patrol_direction < 0
	
	velocity.x = patrol_direction * walk_speed

# --- AI Movement ---
func _move_toward_player():
	if not target_player or not is_instance_valid(target_player):
		target_player = null
		return
	
	var distance_to_player = global_position.distance_to(target_player.global_position)
	var x_diff = target_player.global_position.x - global_position.x 
	
	# 1. Attack Check
	if distance_to_player <= attack_range and can_attack and is_on_floor():
		_start_attack()
		return

	# 2. Deadzone
	if abs(x_diff) < 10.0:
		velocity.x = 0
		return 
	
	# 3. Calculate Direction
	var direction = sign(x_diff)
	
	# Check for ledges
	if floor_raycast and is_on_floor():
		floor_raycast.target_position = Vector2(35 * direction, 35)
		floor_raycast.force_raycast_update()
		
		if not floor_raycast.is_colliding():
			velocity.x = 0
			return
	
	# Apply movement
	velocity.x = direction * walk_speed
	animated_sprite.flip_h = direction < 0

# --- Combat System ---
func _start_attack():
	is_attacking = true
	can_attack = false
	attack_timer = attack_duration
	attack_windup_timer = attack_windup
	attack_cooldown_timer = attack_cooldown
	velocity.x = 0
	hitbox_active = false
	has_dealt_damage = false  # NEW: Reset damage flag
	
	if attack_area:
		attack_area.position.x = 30 if not animated_sprite.flip_h else -30
		attack_area.monitoring = false

func _activate_hitbox():
	if attack_area and is_attacking and not has_dealt_damage:  # NEW: Check damage flag
		attack_area.monitoring = true
		hitbox_active = true
		
		# --- SWING SOUND (LOWER VOLUME) ---
		play_sound(SWING, -15.0)

func _end_attack():
	is_attacking = false
	hitbox_active = false
	has_dealt_damage = false  # NEW: Reset flag
	
	if attack_area:
		attack_area.monitoring = false  # CRITICAL: Disable monitoring
		attack_area.position.x = 0
		
		# NEW: Force clear any overlapping bodies
		await get_tree().process_frame

func _on_attack_area_body_entered(body: Node2D) -> void:
	# NEW: Multiple safety checks
	if not is_attacking or not hitbox_active or has_dealt_damage:
		return
	
	if body == self:
		return
	
	if body.has_method("take_damage"):
		has_dealt_damage = true  # NEW: Mark damage as dealt
		var knockback_dir = global_position.direction_to(body.global_position)
		body.take_damage(attack_damage, knockback_dir * 300.0)
		
		# NEW: Immediately deactivate hitbox after first hit
		_deactivate_hitbox()

func _deactivate_hitbox():
	hitbox_active = false
	if attack_area:
		attack_area.monitoring = false

# --- Health & Damage ---
func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if is_dead or is_dying or invincibility_timer > 0:
		return
	
	current_health -= amount
	
	# --- HURT SOUND (LOWER VOLUME) ---
	play_sound(GOT_HURT, -10.0)
	
	print("Enemy Hit! Health: ", current_health)
	
	if knockback != Vector2.ZERO:
		velocity = knockback
	
	if current_health <= 0:
		die()
	else:
		invincibility_timer = INVINCIBILITY_DURATION
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color.RED, 0.1)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)

func die() -> void:
	if is_dying:
		return
		
	is_dying = true
	is_dead = true
	print("Enemy Died")
	velocity = Vector2.ZERO
	target_player = null
	
	set_collision_layer_value(1, false)
	set_collision_mask_value(1, false)
	
	if attack_area:
		attack_area.monitoring = false
	
	if animated_sprite and animated_sprite.sprite_frames.has_animation("die"):
		animated_sprite.sprite_frames.set_animation_loop("die", false)
		animated_sprite.play("die")
		
		if not animated_sprite.animation_finished.is_connected(_on_death_animation_finished):
			animated_sprite.animation_finished.connect(_on_death_animation_finished)
	else:
		_remove_enemy()

func _on_death_animation_finished():
	if animated_sprite.animation == "die":
		_remove_enemy()

func _remove_enemy():
	print("Removing enemy from scene")
	queue_free()

# --- Animation ---
func _update_animation():
	if is_dead or is_dying:
		return
	
	if is_attacking:
		if animated_sprite.sprite_frames.has_animation("attack"):
			if animated_sprite.animation != "attack":
				animated_sprite.play("attack")
		return
	
	if abs(velocity.x) > 10:
		if animated_sprite.sprite_frames.has_animation("walk"):
			if animated_sprite.animation != "walk":
				animated_sprite.play("walk")
	else:
		if animated_sprite.sprite_frames.has_animation("idle"):
			if animated_sprite.animation != "idle":
				animated_sprite.play("idle")

# --- SOUND HELPER FUNCTION ---
func play_sound(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null: return
	
	var sfx_player = AudioStreamPlayer.new()
	sfx_player.stream = stream
	sfx_player.volume_db = volume_db
	add_child(sfx_player)
	sfx_player.play()
	
	await sfx_player.finished
	sfx_player.queue_free()
