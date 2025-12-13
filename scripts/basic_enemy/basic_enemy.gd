extends CharacterBody2D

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
@export var attack_duration = 1.2  # Full duration for slow attack animation
@export var attack_windup = 0.5  # Delay before hitbox activates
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

# --- Patrol Variables ---
var patrol_direction = 1  # 1 = right, -1 = left
var patrol_start_position = Vector2.ZERO

func _ready() -> void:
	add_to_group("enemy")
	current_health = max_health
	patrol_start_position = global_position
	
	# Setup floor detection raycast - check further ahead
	if not floor_raycast:
		floor_raycast = RayCast2D.new()
		add_child(floor_raycast)
		floor_raycast.enabled = true
		floor_raycast.exclude_parent = true
	floor_raycast.position = Vector2(25, 10)  # Start from body center
	floor_raycast.target_position = Vector2(0, 40)  # Check down further
	
	# Setup wall detection raycast
	if not wall_raycast:
		wall_raycast = RayCast2D.new()
		add_child(wall_raycast)
		wall_raycast.enabled = true
		wall_raycast.exclude_parent = true
	wall_raycast.position = Vector2(0, -5)
	wall_raycast.target_position = Vector2(30, 0)
	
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
	
	# Check for player in range
	_check_for_player()
	
	# AI Behavior
	if is_attacking:
		velocity.x = 0  # Stop moving while attacking
	elif target_player and not is_dead:
		_move_toward_player()
	else:
		_patrol()
	
	move_and_slide()
	_update_animation()

# --- Timer Management ---
func _handle_timers(delta):
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0:
			can_attack = true
	
	if is_attacking:
		attack_timer -= delta
		
		# Handle attack windup - activate hitbox after delay
		if attack_windup_timer > 0:
			attack_windup_timer -= delta
			if attack_windup_timer <= 0 and not hitbox_active:
				_activate_hitbox()
		
		# End attack when duration completes
		if attack_timer <= 0:
			_end_attack()

# --- Player Detection ---
func _check_for_player():
	# Find player in the scene
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		var player = players[0]
		var distance = global_position.distance_to(player.global_position)
		
		if distance <= detection_range:
			target_player = player
		elif distance > detection_range * 1.5:  # Lost player
			target_player = null

# --- Patrol Behavior ---
func _patrol():
	if not is_on_floor():
		velocity.x = 0
		return
	
	# Update raycast positions based on direction
	if floor_raycast:
		floor_raycast.position.x = 25 * patrol_direction
		floor_raycast.target_position = Vector2(0, 40)
		floor_raycast.force_raycast_update()
	
	if wall_raycast:
		wall_raycast.target_position.x = 30 * patrol_direction
		wall_raycast.force_raycast_update()
	
	# Check for ledge or wall
	var should_turn = false
	
	# No floor ahead = ledge detected
	if floor_raycast and not floor_raycast.is_colliding():
		should_turn = true
		print("Enemy: Ledge detected, turning around")
	
	# Wall detected
	if wall_raycast and wall_raycast.is_colliding():
		should_turn = true
		print("Enemy: Wall detected, turning around")
	
	# Check patrol distance limit
	var distance_from_start = abs(global_position.x - patrol_start_position.x)
	if distance_from_start > patrol_distance:
		should_turn = true
	
	if should_turn:
		patrol_direction *= -1
		animated_sprite.flip_h = patrol_direction < 0
	
	# Move in patrol direction
	velocity.x = patrol_direction * walk_speed

# --- AI Movement ---
func _move_toward_player():
	if not target_player or not is_instance_valid(target_player):
		target_player = null
		return
	
	var distance_to_player = global_position.distance_to(target_player.global_position)
	
	# Attack if in range
	if distance_to_player <= attack_range and can_attack and is_on_floor():
		_start_attack()
		return
	
	# Check for ledges when chasing player
	var direction = sign(target_player.global_position.x - global_position.x)
	
	# Update and check floor raycast before moving
	if floor_raycast and is_on_floor():
		floor_raycast.position.x = 25 * direction
		floor_raycast.force_raycast_update()
		
		# Stop if there's a ledge ahead
		if not floor_raycast.is_colliding():
			velocity.x = 0
			return
	
	# Walk toward player
	velocity.x = direction * walk_speed
	
	# Flip sprite to face player
	animated_sprite.flip_h = direction < 0

# --- Combat System ---
func _start_attack():
	is_attacking = true
	can_attack = false
	attack_timer = attack_duration
	attack_windup_timer = attack_windup
	attack_cooldown_timer = attack_cooldown
	velocity.x = 0  # Stop completely
	hitbox_active = false
	
	# Position attack area but DON'T activate yet
	if attack_area:
		attack_area.position.x = 30 if not animated_sprite.flip_h else -30
		attack_area.monitoring = false  # Keep it OFF during windup

func _activate_hitbox():
	# This is called after the windup delay
	if attack_area and is_attacking:
		attack_area.monitoring = true
		hitbox_active = true
		print("Enemy: Hitbox activated!")

func _end_attack():
	is_attacking = false
	hitbox_active = false
	if attack_area:
		attack_area.monitoring = false
		attack_area.position.x = 0

func _on_attack_area_body_entered(body: Node2D) -> void:
	if body == self:
		return
	
	if body.has_method("take_damage"):
		var knockback_dir = global_position.direction_to(body.global_position)
		body.take_damage(attack_damage, knockback_dir * 300.0)

# --- Health & Damage ---
func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if is_dead or is_dying or invincibility_timer > 0:
		return
	
	current_health -= amount
	print("Enemy Hit! Health: ", current_health)
	
	if knockback != Vector2.ZERO:
		velocity = knockback
	
	if current_health <= 0:
		die()
	else:
		invincibility_timer = INVINCIBILITY_DURATION
		# Flash red when hit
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
	
	# Disable collision immediately
	set_collision_layer_value(1, false)
	set_collision_mask_value(1, false)
	
	# Stop any attack
	if attack_area:
		attack_area.monitoring = false
	
	# Play death animation
	if animated_sprite and animated_sprite.sprite_frames.has_animation("die"):
		# Make sure animation doesn't loop
		animated_sprite.sprite_frames.set_animation_loop("die", false)
		animated_sprite.play("die")
		
		# Connect to animation finished if not already
		if not animated_sprite.animation_finished.is_connected(_on_death_animation_finished):
			animated_sprite.animation_finished.connect(_on_death_animation_finished)
	else:
		# No animation, remove immediately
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
	
	# Attack animation has priority and shouldn't be interrupted
	if is_attacking:
		if animated_sprite.sprite_frames.has_animation("attack"):
			if animated_sprite.animation != "attack":
				animated_sprite.play("attack")
		return
	
	# Walking animation
	if abs(velocity.x) > 10:
		if animated_sprite.sprite_frames.has_animation("walk"):
			if animated_sprite.animation != "walk":
				animated_sprite.play("walk")
	else:
		# Idle animation
		if animated_sprite.sprite_frames.has_animation("idle"):
			if animated_sprite.animation != "idle":
				animated_sprite.play("idle")
