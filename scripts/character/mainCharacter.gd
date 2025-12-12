extends CharacterBody2D

# Movement properties
@export var speed = 200.0
@export var acceleration = 1000.0
@export var friction = 400.0
@export var jump_force = -400.0
@export var gravity = 1600.0

# Dash properties
@export var dash_speed = 600.0
@export var dash_duration = 0.2
@export var dash_cooldown = 1.0

# Jump properties
@export var max_jumps = 2
var jumps_remaining = max_jumps

# Animation
@onready var animated_sprite = $AnimatedSprite2D
@onready var collision_shape = $CollisionShape2D

var is_jumping = false
var is_dashing = false
var can_dash = true
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var dash_direction = Vector2.ZERO

func _physics_process(delta):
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
	
	# Handle dash input
	if Input.is_action_just_pressed("dash") and can_dash and not is_dashing:
		_start_dash()
	
	# If dashing, override normal movement
	if is_dashing:
		velocity = dash_direction * dash_speed
		move_and_slide()
		_update_animation(dash_direction)
		return
	
	# Handle horizontal movement
	var input_vector = Input.get_vector("left", "right", "up", "down")
	var desired_velocity = input_vector.x * speed
	
	# Apply acceleration/friction
	if input_vector.x != 0:
		velocity.x = move_toward(velocity.x, desired_velocity, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)
	
	# Handle jumping with double jump
	if Input.is_action_just_pressed("jump") and jumps_remaining > 0:
		velocity.y = jump_force
		is_jumping = true
		jumps_remaining -= 1
	
	# Apply gravity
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
	
	# Get horizontal input only for platformer-style dashing
	var input_x = Input.get_axis("left", "right")
	
	if input_x != 0:
		# Dash horizontally in the input direction
		dash_direction = Vector2(input_x, 0).normalized()
	else:
		# If not moving, dash in the direction the sprite is facing
		dash_direction = Vector2.RIGHT if not animated_sprite.flip_h else Vector2.LEFT

func _update_animation(input_vector):
	# Play dash animation if available
	if is_dashing and animated_sprite.sprite_frames.has_animation("dash"):
		animated_sprite.play("dash")
		return
	
	# Play movement animation
	if input_vector.x != 0:
		animated_sprite.play("run")
		# Flip sprite based on direction
		if input_vector.x > 0:
			animated_sprite.flip_h = false
		elif input_vector.x < 0:
			animated_sprite.flip_h = true
	else:
		animated_sprite.play("idle")
	
	# Optional: Add jump animation
	if is_jumping and animated_sprite.sprite_frames.has_animation("jump"):
		animated_sprite.play("jump")
