extends CharacterBody2D

# Movement properties - Sharper, more responsive like Hollow Knight
@export var speed = 220.0
@export var acceleration = 2000.0  
@export var friction = 800.0  
@export var jump_force = -400.0
@export var gravity = 1600.0

# Dash properties - Hollow Knight style
@export var dash_speed = 650.0
@export var dash_duration = 0.25
@export var dash_cooldown = 0.6  # Shorter cooldown for more fluid gameplay

# Attack properties
@export var attack_damage = 10.0
@export var attack_duration = 0.2  # Shorter, snappier attacks
@export var attack_cooldown = 0.3  # Can attack more frequently
@export var attack_knockback = 200.0  # Knockback force applied to enemies

# Jump properties
@export var max_jumps = 2
var jumps_remaining = max_jumps

# Nodes
@onready var animated_sprite = $AnimatedSprite2D
@onready var collision_shape = $CollisionShape2D
# Reference to the Area2D used for hitting enemies
@onready var attack_area = $AttackArea2D 

var is_jumping = false
var is_dashing = false
var can_dash = true
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var dash_direction = Vector2.ZERO

# Attack state variables
var is_attacking = false
var can_attack = true
var attack_timer = 0.0
var attack_cooldown_timer = 0.0

func _ready() -> void:
	add_to_group("player")
	# Disable attack hitbox by default
	if attack_area:
		attack_area.monitoring = false

func _physics_process(delta):
	# Update attack timers
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0:
			can_attack = true
			
	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0:
			_end_attack()

	# Update dash cooldown timer
	if not can_dash:
		dash_cooldown_timer -= delta
		if dash_cooldown_timer <= 0:
			can_dash = true
	
	# Update dash duration timer
	if is_dashing:
		dash_timer -= delta
		if dash_timer <= 0:
			is_dashing = false
			# Stop momentum after dash ends (Hollow Knight style)
			velocity.x = 0
			velocity.y = 0
	
	# Handle dash input
	if Input.is_action_just_pressed("dash") and can_dash and not is_dashing:
		_start_dash()
	
	# HOLLOW KNIGHT STYLE DASH: Linear movement, no gravity
	if is_dashing:
		velocity = dash_direction * dash_speed  # Pure horizontal dash
		move_and_slide()
		_update_animation(dash_direction)
		return  # Skip gravity and normal movement during dash

	# Handle Attack Input - can attack while moving now
	if Input.is_action_just_pressed("attack") and can_attack and not is_dashing:
		_start_attack()
	
	# REMOVED: Stop movement while attacking - now you can move while attacking!
	# This makes combat more fluid like in Hollow Knight

	# Handle horizontal movement - SHARPER, more responsive
	var input_vector = Input.get_vector("left", "right", "up", "down")
	var desired_velocity = input_vector.x * speed
	
	# Apply acceleration/friction with higher values for snappy feel
	if input_vector.x != 0:
		velocity.x = move_toward(velocity.x, desired_velocity, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)
	
	# Handle jumping with double jump
	if Input.is_action_just_pressed("jump") and jumps_remaining > 0:
		velocity.y = jump_force
		is_jumping = true
		jumps_remaining -= 1
	
	# Apply gravity (only when NOT dashing)
	if not is_on_floor():
		velocity.y += gravity * delta
	else:
		is_jumping = false
		jumps_remaining = max_jumps  # Reset jumps when landing
		if velocity.y > 0:
			velocity.y = 0
	
	# Move the character
	move_and_slide()
	
	# Update animations
	_update_animation(input_vector)

func _start_dash():
	is_dashing = true
	can_dash = false
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	
	# Cancel attack if we dash
	if is_attacking:
		_end_attack()
	
	var input_x = Input.get_axis("left", "right")
	
	# Determine dash direction based on input or facing direction
	if input_x != 0:
		dash_direction = Vector2(input_x, 0).normalized()
	else:
		dash_direction = Vector2.RIGHT if not animated_sprite.flip_h else Vector2.LEFT
	
	# Lock vertical velocity to 0 for pure horizontal dash
	velocity.y = 0

# Start the attack logic
func _start_attack():
	is_attacking = true
	can_attack = false
	attack_timer = attack_duration
	attack_cooldown_timer = attack_cooldown
	
	# Enable the hitbox
	if attack_area:
		attack_area.monitoring = true
		
	# Play attack animation immediately
	if animated_sprite.sprite_frames.has_animation("attack"):
		animated_sprite.play("attack")

# Clean up attack state
func _end_attack():
	is_attacking = false
	if attack_area:
		attack_area.monitoring = false
	# Animation update will happen in next physics process call

func _update_animation(input_vector):
	# Update sprite direction based on movement (even while attacking)
	if input_vector.x > 0:
		animated_sprite.flip_h = false
		# Flip the attack area to match direction
		if attack_area: attack_area.scale.x = 1 
	elif input_vector.x < 0:
		animated_sprite.flip_h = true
		# Flip the attack area to match direction
		if attack_area: attack_area.scale.x = -1
	
	# Priority: Attack animation if attacking
	if is_attacking:
		if animated_sprite.animation != "attack":
			animated_sprite.play("attack")
		return

	# Play dash animation if available
	if is_dashing and animated_sprite.sprite_frames.has_animation("dash"):
		animated_sprite.play("dash")
		return
	
	# Play movement animation
	if input_vector.x != 0:
		animated_sprite.play("run")
	else:
		animated_sprite.play("idle")
	
	# Optional: Add jump animation
	if is_jumping and animated_sprite.sprite_frames.has_animation("jump"):
		animated_sprite.play("jump")

# Connect this signal in the editor!
# Select your AttackArea2D node -> Node tab -> Signals -> body_entered -> Connect to this script
func _on_attack_area_2d_body_entered(body):
	if body.has_method("take_damage"):
		# Calculate knockback direction (away from player)
		var knockback_dir = global_position.direction_to(body.global_position)
		
		# Deal damage and apply knockback
		body.take_damage(attack_damage, knockback_dir * attack_knockback)
		print("Hit enemy for ", attack_damage, " damage!")

# Player takes damage from enemies
func take_damage(amount: float, knockback_force: Vector2 = Vector2.ZERO) -> void:
	print("Player takes ", amount, " damage!")
	
	# Apply knockback
	if knockback_force != Vector2.ZERO:
		velocity = knockback_force
	
	# Add your health system here
	# health -= amount
	# if health <= 0:
	#     die()
