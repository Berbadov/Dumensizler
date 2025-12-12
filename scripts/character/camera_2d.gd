extends Camera2D

# Camera properties
@export var follow_smoothness = 5.0
@export var zoom_speed = 0.1
@export var min_zoom = 0.8
@export var max_zoom = 3.0

# Offset from player
@export var offset_x = 0.0
@export var offset_y = -50.0

@onready var player = get_parent()

func _ready():
	# Set initial camera properties
	enabled = true
	set_physics_process(true)

func _physics_process(delta):
	if player:
		# Smooth follow with offset
		var target_position = player.global_position + Vector2(offset_x, offset_y)
		global_position = global_position.lerp(target_position, follow_smoothness * delta)
		
