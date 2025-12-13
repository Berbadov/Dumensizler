extends CharacterBody2D

## Boss with enhanced dash attacks and surprise abilities

@export_group("Stats")
@export var max_health := 100.0
@export var move_speed := 150.0
@export var dash_speed := 500.0

@export_group("AI Behavior")
@export var decision_cooldown := 0.5
@export var attack_telegraph_time := 0.3
@export var keep_distance := 60.0
@export var aggression := 0.7  # 0-1, higher = more aggressive surprise attacks

@export_group("Attack Settings")
@export var attack_damage := 15.0
@export var attack_range := 80.0
@export var attack_cooldown := 1.5
@export var attack_duration := 0.5

@export_group("Dash Settings")
@export var dash_distance := 250.0
@export var dash_cooldown := 3.0
@export var dash_duration := 0.3
@export var dash_contact_damage := 20.0  # Damage dealt when dashing into player

@export_group("Enhanced Dash Types")
@export var surprise_dash_enabled := true
@export var surprise_dash_speed := 700.0  # Faster, less telegraphed
@export var surprise_dash_chance := 0.3  # 30% chance of surprise dash

@export var charge_dash_enabled := true
@export var charge_dash_speed := 800.0
@export var charge_dash_telegraph := 0.6  # Longer windup for charge
@export var charge_dash_chance := 0.25

@export var multi_dash_enabled := true
@export var multi_dash_count := 3  # Number of consecutive dashes
@export var multi_dash_delay := 0.15  # Delay between dashes
@export var multi_dash_chance := 0.2

@export_group("Combo Attacks")
@export var dash_slash_combo_enabled := true  # Dash then immediately attack
@export var dash_slam_combo_enabled := true   # Dash with ground slam on landing
@export var slam_aoe_range := 120.0
@export var slam_damage := 25.0

@export_group("Dash Trace Effect")
@export var enable_dash_trace := true
@export var trace_interval := 0.05
@export var trace_duration := 0.4
@export var trace_color := Color(1.0, 1.0, 1.0, 0.5)
@export var trace_fade := true

@export_group("Target")
@export var player: Node2D

@export_group("Animation")
@export var animated_sprite: AnimatedSprite2D
@export var idle_animation := "idle"
@export var attack_animation := "attack"
@export var dash_animation := "dash"
@export var charge_animation := "charge"  # Optional windup animation
@export var slam_animation := "slam"
@export var die_animation := "die"
@export var flip_sprite := true

var health: float
var attack_timer := 0.0
var dash_timer := 0.0
var decision_timer := 0.0
var is_attacking := false
var is_dashing := false
var is_charging := false
var dash_direction := Vector2.ZERO
var trace_timer := 0.0
var dash_type := "normal"  # "normal", "surprise", "charge", "multi"
var dashes_remaining := 0
var can_damage_on_dash := false

func _ready() -> void:
	health = max_health
	if not player:
		player = get_tree().get_first_node_in_group("player")
	
	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	
	_play_animation(idle_animation)

func _physics_process(delta: float) -> void:
	if attack_timer > 0:
		attack_timer -= delta
	if dash_timer > 0:
		dash_timer -= delta
	if decision_timer > 0:
		decision_timer -= delta
	
	if is_charging:
		_process_charging(delta)
	elif is_dashing:
		_process_dash(delta)
	elif is_attacking:
		_process_attack(delta)
	else:
		_process_ai(delta)
	
	if flip_sprite and animated_sprite and velocity.x != 0:
		animated_sprite.flip_h = velocity.x < 0
	
	move_and_slide()

func _process_ai(delta: float) -> void:
	if not player:
		return
	
	var distance_to_player = global_position.distance_to(player.global_position)
	var direction = global_position.direction_to(player.global_position)
	
	if decision_timer <= 0:
		decision_timer = decision_cooldown
		
		# Enhanced decision making with surprise attacks
		if dash_timer <= 0:
			var dash_roll = randf()
			
			# Close range: High chance of surprise dash attack
			if distance_to_player <= attack_range * 1.5 and dash_roll < aggression:
				if surprise_dash_enabled and randf() < surprise_dash_chance:
					start_surprise_dash(direction)
					return
			
			# Medium range: Try combo attacks
			if distance_to_player > 150 and distance_to_player < 350:
				if multi_dash_enabled and randf() < multi_dash_chance:
					start_multi_dash(direction)
					return
				elif charge_dash_enabled and randf() < charge_dash_chance:
					start_charge_dash(direction)
					return
			
			# Long range: Normal or charge dash
			if distance_to_player > 250:
				if charge_dash_enabled and randf() < 0.4:
					start_charge_dash(direction)
				else:
					start_dash(direction, "normal")
				return
		
		# Attack logic with combo potential
		if attack_timer <= 0 and distance_to_player <= attack_range:
			# Sometimes follow up dash with immediate attack
			if dash_slash_combo_enabled and randf() < 0.3:
				start_attack()
			else:
				start_attack()
			return
	
	# Movement behavior
	if distance_to_player > attack_range:
		velocity = direction * move_speed
		_play_animation(idle_animation)
	elif distance_to_player < keep_distance:
		velocity = -direction * move_speed * 0.7
		_play_animation(idle_animation)
	else:
		var perpendicular = Vector2(-direction.y, direction.x)
		velocity = perpendicular * move_speed * 0.5
		_play_animation(idle_animation)

func start_dash(direction: Vector2, type: String = "normal") -> void:
	is_dashing = true
	dash_timer = dash_cooldown
	dash_direction = direction.normalized()
	dash_type = type
	can_damage_on_dash = true
	
	_play_animation(dash_animation)
	
	await get_tree().create_timer(dash_duration).timeout
	is_dashing = false
	can_damage_on_dash = false

func start_surprise_dash(direction: Vector2) -> void:
	"""Fast, aggressive dash with minimal telegraph"""
	is_dashing = true
	dash_timer = dash_cooldown * 0.7  # Shorter cooldown
	dash_direction = direction.normalized()
	dash_type = "surprise"
	can_damage_on_dash = true
	
	_play_animation(dash_animation)
	
	# Very brief or no telegraph
	await get_tree().create_timer(0.05).timeout
	
	# Shorter dash duration but faster
	await get_tree().create_timer(dash_duration * 0.8).timeout
	is_dashing = false
	can_damage_on_dash = false

func start_charge_dash(direction: Vector2) -> void:
	"""Telegraphed powerful dash with more damage"""
	is_charging = true
	dash_direction = direction.normalized()
	dash_type = "charge"
	velocity = Vector2.ZERO
	
	# Play charge animation if available
	if animated_sprite and animated_sprite.sprite_frames.has_animation(charge_animation):
		_play_animation(charge_animation)
	else:
		_play_animation(idle_animation)
	
	# Visual telegraph - boss glows or shakes
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color(1.5, 1.2, 1.2), charge_dash_telegraph * 0.5)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, charge_dash_telegraph * 0.5)
	
	await get_tree().create_timer(charge_dash_telegraph).timeout
	
	# Execute the charge
	is_charging = false
	is_dashing = true
	dash_timer = dash_cooldown
	can_damage_on_dash = true
	
	_play_animation(dash_animation)
	
	# Longer, faster dash
	await get_tree().create_timer(dash_duration * 1.2).timeout
	
	is_dashing = false
	can_damage_on_dash = false
	
	# Optional: Slam on landing
	if dash_slam_combo_enabled and randf() < 0.5:
		perform_slam()

func start_multi_dash(initial_direction: Vector2) -> void:
	"""Perform multiple quick dashes in succession"""
	dashes_remaining = multi_dash_count
	dash_timer = dash_cooldown * 1.5  # Longer cooldown for multi-dash
	dash_type = "multi"
	
	while dashes_remaining > 0:
		# Recalculate direction to player each dash
		if player:
			dash_direction = global_position.direction_to(player.global_position).normalized()
		else:
			dash_direction = initial_direction.normalized()
		
		is_dashing = true
		can_damage_on_dash = true
		_play_animation(dash_animation)
		
		await get_tree().create_timer(dash_duration * 0.6).timeout
		
		is_dashing = false
		can_damage_on_dash = false
		dashes_remaining -= 1
		
		if dashes_remaining > 0:
			await get_tree().create_timer(multi_dash_delay).timeout

func _process_charging(_delta: float) -> void:
	# Stay still while charging
	velocity = Vector2.ZERO

func _process_dash(_delta: float) -> void:
	var current_speed = dash_speed
	
	# Adjust speed based on dash type
	match dash_type:
		"surprise":
			current_speed = surprise_dash_speed
		"charge":
			current_speed = charge_dash_speed
		"multi":
			current_speed = dash_speed * 1.2
	
	velocity = dash_direction * current_speed
	
	# Check for collision with player during dash
	if can_damage_on_dash and player:
		var distance = global_position.distance_to(player.global_position)
		if distance < 40:  # Hit detection radius
			hit_player_with_dash()
	
	# Spawn dash traces
	if enable_dash_trace:
		trace_timer -= _delta
		if trace_timer <= 0:
			_spawn_dash_trace()
			trace_timer = trace_interval

func hit_player_with_dash() -> void:
	"""Deal damage when dashing into player"""
	if not can_damage_on_dash:
		return
	
	can_damage_on_dash = false  # Only damage once per dash
	
	var damage = dash_contact_damage
	if dash_type == "charge":
		damage *= 1.5  # Charge dash does more damage
	
	if player.has_method("take_damage"):
		player.take_damage(damage)
	
	# Knockback player
	if player.has_method("apply_knockback"):
		player.apply_knockback(dash_direction * 300)
	
	print("Boss dash attack hits for ", damage, " damage!")

func perform_slam() -> void:
	"""Ground slam AOE attack after dash"""
	_play_animation(slam_animation if animated_sprite and animated_sprite.sprite_frames.has_animation(slam_animation) else attack_animation)
	
	await get_tree().create_timer(0.2).timeout
	
	# Check if player is in AOE range
	if player:
		var distance = global_position.distance_to(player.global_position)
		if distance <= slam_aoe_range:
			if player.has_method("take_damage"):
				player.take_damage(slam_damage)
			print("Ground slam hits for ", slam_damage, " damage!")
	
	# Visual effect - create shockwave (optional)
	create_shockwave_effect()
	
	await get_tree().create_timer(0.3).timeout

func create_shockwave_effect() -> void:
	"""Visual shockwave effect for slam"""
	# Create a simple expanding circle effect
	var shockwave = Node2D.new()
	get_parent().add_child(shockwave)
	shockwave.global_position = global_position
	shockwave.z_index = z_index - 1
	
	# Draw circle using a Polygon2D or particles
	# This is a simple implementation - you can enhance with particles
	var circle = Polygon2D.new()
	var points = PackedVector2Array()
	var segments = 32
	for i in range(segments + 1):
		var angle = (i * TAU) / segments
		points.append(Vector2(cos(angle), sin(angle)) * 20)
	circle.polygon = points
	circle.color = Color(1, 0.5, 0.2, 0.6)
	shockwave.add_child(circle)
	
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(circle, "scale", Vector2(slam_aoe_range / 20, slam_aoe_range / 20), 0.3)
	tween.tween_property(circle, "modulate:a", 0.0, 0.3)
	tween.tween_callback(shockwave.queue_free)

func start_attack() -> void:
	is_attacking = true
	attack_timer = attack_cooldown
	velocity = Vector2.ZERO
	
	_play_animation(attack_animation)
	
	await get_tree().create_timer(attack_telegraph_time).timeout
	_perform_attack()
	
	await get_tree().create_timer(attack_duration - attack_telegraph_time).timeout
	is_attacking = false

func _perform_attack() -> void:
	if not player:
		return
	
	var distance = global_position.distance_to(player.global_position)
	if distance <= attack_range:
		if player.has_method("take_damage"):
			player.take_damage(attack_damage)
		print("Boss attacks for ", attack_damage, " damage!")

func _process_attack(_delta: float) -> void:
	velocity = Vector2.ZERO

func take_damage(amount: float) -> void:
	health -= amount
	print("Boss takes ", amount, " damage! Health: ", health)
	
	# Get more aggressive when low health
	if health < max_health * 0.3:
		aggression = min(aggression + 0.2, 1.0)
		decision_cooldown = max(decision_cooldown - 0.1, 0.2)
	
	if health <= 0:
		die()

func die() -> void:
	print("Boss defeated!")
	_play_animation(die_animation)
	set_physics_process(false)
	
	if animated_sprite and animated_sprite.sprite_frames.has_animation(die_animation):
		await animated_sprite.animation_finished
	else:
		await get_tree().create_timer(1.0).timeout
	
	queue_free()

func _spawn_dash_trace() -> void:
	var trace = AnimatedSprite2D.new()
	
	if animated_sprite:
		trace.sprite_frames = animated_sprite.sprite_frames
		trace.animation = animated_sprite.animation
		trace.frame = animated_sprite.frame
		trace.scale = animated_sprite.scale
		trace.rotation = animated_sprite.rotation
		trace.offset = animated_sprite.offset
		trace.flip_h = animated_sprite.flip_h
		trace.flip_v = animated_sprite.flip_v
	
	trace.global_position = global_position
	
	# Color trace based on dash type
	var color = trace_color
	match dash_type:
		"surprise":
			color = Color(1.0, 0.3, 0.3, 0.6)  # Red for surprise
		"charge":
			color = Color(1.0, 0.8, 0.2, 0.7)  # Orange for charge
		"multi":
			color = Color(0.5, 0.5, 1.0, 0.5)  # Blue for multi
	
	trace.modulate = color
	trace.z_index = z_index - 1
	
	get_parent().add_child(trace)
	
	if trace_fade:
		var tween = create_tween()
		tween.tween_property(trace, "modulate:a", 0.0, trace_duration)
		tween.tween_callback(trace.queue_free)
	else:
		await get_tree().create_timer(trace_duration).timeout
		trace.queue_free()

func _play_animation(anim_name: String) -> void:
	if animated_sprite and animated_sprite.sprite_frames.has_animation(anim_name):
		if animated_sprite.animation != anim_name:
			animated_sprite.play(anim_name)
