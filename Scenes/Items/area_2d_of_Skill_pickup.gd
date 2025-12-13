extends Area2D

# =============================================================================
# SKILL PICKUP / INTERACTABLE NODE
# Collects skill points when player presses interact
# =============================================================================

@export var pickup_sound: AudioStream # Optional: Drag a sound effect here
@export var auto_pickup: bool = false # If true, no interact key needed

var player_in_range: CharacterBody2D = null
var is_collected: bool = false

# Visual feedback (optional)
@onready var sprite: Sprite2D = $Sprite2D if has_node("Sprite2D") else null
@onready var particles: GPUParticles2D = $GPUParticles2D if has_node("GPUParticles2D") else null
@onready var prompt_label: Label = $PromptLabel if has_node("PromptLabel") else null

func _ready() -> void:
	# Connect signals
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	
	# Hide interaction prompt initially
	if prompt_label:
		prompt_label.visible = false
	
	# Optional: Add floating animation
	_start_idle_animation()

func _process(_delta: float) -> void:
	if is_collected:
		return
	
	# Check for interaction
	if player_in_range:
		if auto_pickup or Input.is_action_just_pressed("interact"):
			_collect_skill()

func _collect_skill() -> void:
	"""Collect the skill and give it to the player"""
	if is_collected or player_in_range == null:
		return
	
	is_collected = true
	
	# Give skill point to player
	if player_in_range.has_method("gain_skill_point"):
		player_in_range.gain_skill_point()
	else:
		push_warning("Player doesn't have gain_skill_point() method!")
	
	# Play collection effects
	_play_collection_effects()
	
	# Remove the pickup after a short delay
	await get_tree().create_timer(0.3).timeout
	queue_free()

func _play_collection_effects() -> void:
	"""Visual and audio feedback for collection"""
	# Play sound
	if pickup_sound:
		var audio_player: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		audio_player.stream = pickup_sound
		audio_player.volume_db = -5.0
		add_child(audio_player)
		audio_player.play()
	
	# Particle effect
	if particles:
		particles.emitting = true
	
	# Hide sprite and prompt
	if sprite:
		# Fade out and scale up
		var tween: Tween = create_tween()
		tween.set_parallel(true)
		tween.tween_property(sprite, "modulate:a", 0.0, 0.3)
		tween.tween_property(sprite, "scale", Vector2(2, 2), 0.3)
	
	if prompt_label:
		prompt_label.visible = false
	
	# Disable collision
	monitoring = false
	monitorable = false

func _start_idle_animation() -> void:
	"""Floating idle animation"""
	if sprite:
		var tween: Tween = create_tween()
		tween.set_loops()
		tween.tween_property(sprite, "position:y", -5, 1.0).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tween.tween_property(sprite, "position:y", 5, 1.0).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_range = body
		
		# Show interaction prompt
		if prompt_label and not auto_pickup:
			prompt_label.visible = true
			prompt_label.text = "[E] Collect Skill"
		
		# Highlight effect
		if sprite:
			var tween: Tween = create_tween()
			tween.tween_property(sprite, "modulate", Color(1.5, 1.5, 1.5), 0.2)

func _on_body_exited(body: Node2D) -> void:
	if body == player_in_range:
		player_in_range = null
		
		# Hide interaction prompt
		if prompt_label:
			prompt_label.visible = false
		
		# Remove highlight
		if sprite:
			var tween: Tween = create_tween()
			tween.tween_property(sprite, "modulate", Color.WHITE, 0.2)
