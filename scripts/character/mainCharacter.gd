extends CharacterBody2D

# Movement properties
@export var speed = 200.0
@export var acceleration = 500.0
@export var friction = 400.0
@export var jump_force = -400.0
@export var gravity = 800.0

# Animation
@onready var animated_sprite = $AnimatedSprite2D
@onready var collision_shape = $CollisionShape2D

var is_jumping = false

func _physics_process(delta):
	# Handle horizontal movement
	var input_vector = Input.get_vector("left", "right", "up", "down")
	var desired_velocity = input_vector.x * speed
	
	# Apply acceleration/friction
	if input_vector.x != 0:
		velocity.x = move_toward(velocity.x, desired_velocity, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)
	
	# Handle jumping
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_force
		is_jumping = true
	
	# Apply gravity
	if not is_on_floor():
		velocity.y += gravity * delta
	else:
		is_jumping = false
		if velocity.y > 0:
			velocity.y = 0
	
	# Move the character
	move_and_slide()
	
	# Update animations
	_update_animation(input_vector)

func _update_animation(input_vector):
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
