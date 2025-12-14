extends CharacterBody2D

# --- SOUNDS ---
const DASH_SOUND = preload("uid://dfu7h01b6rss0")
const GOT_HURT = preload("uid://7orhrc3i20pv")
const SWING_SOUND = preload("uid://dk6oe3bjavpcc")

## Boss with visuals, better structure, and detection mechanic

@export_group("Stats")
@export var max_health := 1.0
@export var move_speed := 120.0  
@export var dash_speed := 300.0  
@export var invulnerability_duration := 1.0

@export_group("AI Behavior")
@export var decision_cooldown := 0.5  
@export var attack_telegraph_time := 0.8  
@export var keep_distance := 60.0
@export var aggression := 0.5  
@export var hover_height_high := 120.0 # High flying altitude
@export var hover_height_low := 20.0   # Low swooping altitude

@export_group("Detection")
@export var detection_range := 400.0  
@export var lose_detection_delay := 2.0  
@export var show_detection_indicator := true  

@export_group("Attack Settings")
@export var attack_damage := 15.0
@export var attack_range := 80.0
@export var attack_cooldown := 2.0  
@export var attack_duration := 0.6  

@export_group("Dash Settings")
@export var dash_distance := 250.0
@export var dash_cooldown := 3.0 
@export var dash_duration := 0.5  
@export var dash_contact_damage := 20.0 
@export var trace_interval := 0.05

@export_group("Enhanced Dash Types")
@export var surprise_dash_enabled := true
@export var surprise_dash_speed := 400.0  
@export var surprise_dash_chance := 0.2  

@export var charge_dash_enabled := true
@export var charge_dash_speed := 550.0  
@export var charge_dash_telegraph := 1.5  
@export var charge_dash_chance := 0.2  

@export var multi_dash_enabled := true
@export var multi_dash_count := 2  
@export var multi_dash_delay := 0.3  
@export var multi_dash_chance := 0.15  

@export_group("Nodes")
@export var warning_icon: Sprite2D
@export var aim_line: Line2D
@export var raycast: RayCast2D
@export var animated_sprite: AnimatedSprite2D
@export var hitbox_area: Area2D
@export var detection_area: Area2D
@onready var dash_collision: CollisionShape2D = $DashCollision

@export_group("Personality")
@export var idle_pause_chance := 0.3  
@export var idle_pause_duration := 1.5  
@export var attack_anticipation := 0.3

@export_group("Drops")
const SKILL_POINT_SCENE = preload("res://Scenes/Items/skill_pick_up_2.tscn")
@export var drop_skill_point_on_death := true
@export var skill_point_spawn_offset := Vector2(0, -20)  # Spawn above boss


# LEVEL TRANSITION
@export_group("Level Transition")
@export var LEVEL_2_SCENE:= "res://Scenes/levels/level_2.tscn"
@export var transition_delay := 10.0  # Seconds to wait before loading next level



# State variables
var player: Node2D
var health: float
var attack_timer := 0.0
var dash_timer := 0.0
var decision_timer := 0.0
var trace_timer := 0.0
var is_invulnerable := false

var is_attacking := false
var is_dashing := false
var is_charging := false
var is_dead := false
var is_pausing := false  

# Dynamic Hover Variables
var current_hover_target := 100.0
var hover_change_timer := 0.0

# Detection variables
var player_detected := false
var player_in_detection_area := false
var detection_lost_timer := 0.0

var dash_direction := Vector2.ZERO
var dash_type := "normal"
var dashes_remaining := 0
var can_damage_on_dash := false
var last_attack_direction := Vector2.RIGHT  

func _ready() -> void:
	health = max_health
	player = get_tree().get_first_node_in_group("player")
	
	# Disable World Collision so he can fly through floors
	set_collision_mask_value(1, false) 
	
	# Ensure dash collision starts disabled
	if dash_collision:
		dash_collision.disabled = true
	
	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not warning_icon:
		warning_icon = get_node_or_null("WarningIcon")
	if not aim_line:
		aim_line = get_node_or_null("AimLine")
	if not raycast:
		raycast = get_node_or_null("RayCast2D")
	if not hitbox_area:
		hitbox_area = get_node_or_null("HitboxArea")
	if not detection_area:
		detection_area = get_node_or_null("DetectionCollision")
	
	if warning_icon: 
		warning_icon.visible = false
	if aim_line: 
		aim_line.visible = false
		aim_line.z_index = -1
	
	if raycast:
		raycast.enabled = true
		raycast.collision_mask = 1  
	
	# Setup detection area
	if detection_area:
		detection_area.body_entered.connect(_on_detection_area_entered)
		detection_area.body_exited.connect(_on_detection_area_exited)
		
		# Configure detection area if it has a CollisionShape2D
		var collision_shape = detection_area.get_node_or_null("CollisionShape2D")
		if collision_shape and collision_shape.shape is CircleShape2D:
			collision_shape.shape.radius = detection_range
	
	_play_animation("idle")

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	
	if attack_timer > 0: 
		attack_timer -= delta
	if dash_timer > 0: 
		dash_timer -= delta
	if decision_timer > 0: 
		decision_timer -= delta
	if trace_timer > 0:
		trace_timer -= delta
	
	# Randomly change hover height for dynamic movement
	hover_change_timer -= delta
	if hover_change_timer <= 0:
		if randf() > 0.5:
			current_hover_target = hover_height_high
		else:
			current_hover_target = hover_height_low
		hover_change_timer = randf_range(2.0, 4.0)

	# Update detection status
	_update_detection(delta)
	
	if player and raycast:
		raycast.target_position = to_local(player.global_position)
	
	if player and animated_sprite and not is_dead:
		var x_diff = player.global_position.x - global_position.x
		
		# FIX: Deadzone so he doesn't flip rapidly when directly above
		if abs(x_diff) > 10.0:
			animated_sprite.flip_h = x_diff < 0
	
	# Only apply separation if player is detected
	if player and not is_dashing and player_detected:
		var distance_to_player = global_position.distance_to(player.global_position)
		var min_separation = 40.0  
		
		if distance_to_player < min_separation:
			var push_direction = global_position.direction_to(player.global_position)
			velocity = -push_direction * move_speed * 0.5
	
	if is_pausing:
		_process_pause(delta)
	elif is_charging:
		_process_charging(delta)
	elif is_dashing:
		_process_dash(delta)
	elif is_attacking:
		_process_attack(delta)
	else:
		_process_ai(delta)
	
	move_and_slide()

# --- DETECTION SYSTEM ---

func _on_detection_area_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_detection_area = true
		detection_lost_timer = 0.0
		
		if not player_detected:
			player_detected = true
			_on_player_detected()

func _on_detection_area_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_detection_area = false
		# Start countdown to lose detection

func _update_detection(delta: float) -> void:
	# If player is not in detection area, start losing detection
	if not player_in_detection_area and player_detected:
		detection_lost_timer += delta
		
		if detection_lost_timer >= lose_detection_delay:
			player_detected = false
			_on_player_lost()
	else:
		detection_lost_timer = 0.0

func _on_player_detected() -> void:
	# Visual/audio feedback when player is detected
	if show_detection_indicator and warning_icon:
		warning_icon.visible = true
		warning_icon.modulate = Color(1, 1, 0, 1)  # Yellow for detection
		
		var tween = create_tween()
		tween.tween_property(warning_icon, "scale", Vector2(1.0, 1.0), 0.2).from(Vector2.ZERO)
		tween.tween_interval(0.5)
		tween.tween_property(warning_icon, "modulate:a", 0.0, 0.3)
		tween.tween_callback(func(): warning_icon.visible = false)
	
	print("Boss detected player!")

func _on_player_lost() -> void:
	# Player has left detection range
	print("Boss lost sight of player")

# --- AI BEHAVIOR ---

func _process_ai(delta: float) -> void:
	# If player is not detected, just idle
	if not player_detected or not player:
		velocity = Vector2.ZERO
		_play_animation("idle")
		return
	
	var distance_to_player = global_position.distance_to(player.global_position)
	var direction = global_position.direction_to(player.global_position)
	
	# Calculate Dynamic Hover target
	# If preparing to attack (attack timer low), force LOW hover
	var active_hover_height = current_hover_target
	if attack_timer < 0.5:
		active_hover_height = hover_height_low
		
	var hover_target = player.global_position + Vector2(0, -active_hover_height)
	var direction_to_hover = global_position.direction_to(hover_target)
	
	var can_see_player = true
	if raycast:
		raycast.force_raycast_update()
		if raycast.is_colliding():
			var collider = raycast.get_collider()
			if collider and not collider.is_in_group("player"):
				can_see_player = false

	if decision_timer <= 0 and can_see_player:
		decision_timer = decision_cooldown
		
		if dash_timer <= 0:
			if distance_to_player <= attack_range * 1.5:
				if surprise_dash_enabled and randf() < 0.4:  
					start_surprise_dash(direction)
					return
			
			elif distance_to_player > 150 and distance_to_player < 350:
				if charge_dash_enabled and randf() < 0.5:  
					start_charge_dash(direction)
					return
				elif multi_dash_enabled and randf() < 0.3:
					start_multi_dash(direction)
					return
			
			elif distance_to_player > 250:
				if charge_dash_enabled:
					start_charge_dash(direction)
				else:
					start_dash(direction, "normal")
				return
		
		if attack_timer <= 0 and distance_to_player <= attack_range:
			start_attack()
			return
	
	# --- MOVEMENT & ALTITUDE CORRECTION ---
	
	# 1. Altitude Correction (Fly up if below floor/player)
	if global_position.y > player.global_position.y:
		velocity.y = -move_speed * 1.5
		
		# Only adjust X if not directly above player (prevents jitter)
		if abs(player.global_position.x - global_position.x) > 10.0:
			velocity.x = lerp(velocity.x, direction.x * move_speed, 2.0 * delta)
		else:
			velocity.x = lerp(velocity.x, 0.0, 5.0 * delta) # Slow down X movement
			
		_play_animation("run")
		return 
		
	# 2. Normal Hover Movement
	if distance_to_player > attack_range:
		velocity = direction_to_hover * move_speed
		_play_animation("run")
	elif distance_to_player < keep_distance:
		velocity = -direction * move_speed * 0.7
		_play_animation("run")
	else:
		# Hover in place
		velocity = direction_to_hover * (move_speed * 0.5)
		_play_animation("idle")

# --- VISUAL TELEGRAPH FUNCTIONS ---

func show_warning_indicator(duration: float) -> void:
	if not warning_icon: 
		return
	
	warning_icon.position = Vector2(0, -50)  
	warning_icon.visible = true
	warning_icon.scale = Vector2.ZERO
	warning_icon.modulate = Color.WHITE
	warning_icon.modulate.a = 1.0
	
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(warning_icon, "scale", Vector2(0.8, 0.8), 0.15).set_trans(Tween.TRANS_BACK)
	tween.tween_property(warning_icon, "modulate", Color(1, 0, 0), 0.15)
	tween.set_parallel(false)
	tween.tween_interval(duration * 0.5)
	tween.tween_property(warning_icon, "modulate:a", 0.0, duration * 0.4)
	tween.tween_callback(func(): warning_icon.visible = false)

func start_idle_pause() -> void:
	is_pausing = true
	velocity = Vector2.ZERO
	_play_animation("idle")
	
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale:y", 1.1, 0.2).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(animated_sprite, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_QUAD)
	
	await get_tree().create_timer(idle_pause_duration).timeout
	is_pausing = false

func show_aim_line(target_pos: Vector2, duration: float) -> void:
	if not aim_line: 
		return
	
	aim_line.clear_points()
	aim_line.add_point(Vector2.ZERO)
	aim_line.add_point(to_local(target_pos))
	aim_line.visible = true
	aim_line.width = 10.0
	aim_line.default_color = Color(1, 0, 0, 0.5)
	
	var tween = create_tween()
	tween.tween_property(aim_line, "width", 0.0, duration)
	tween.tween_callback(func(): aim_line.visible = false)

# --- DASH FUNCTIONS ---

func start_dash(direction: Vector2, type: String = "normal") -> void:
	show_warning_indicator(0.5)  
	await get_tree().create_timer(0.4).timeout  
	
	is_dashing = true
	dash_timer = dash_cooldown
	
	# Aim slightly higher than player center
	var target_vec = direction
	if player:
		target_vec = global_position.direction_to(player.global_position + Vector2(0, -20))
		
	dash_direction = target_vec.normalized()
	dash_type = type
	can_damage_on_dash = true
	trace_timer = 0.0
	
	# Enable separate dash collision
	if dash_collision:
		dash_collision.set_deferred("disabled", false)
	
	play_sound(DASH_SOUND, -10.0) # Sound Trigger
	_play_animation("dash")
	
	await get_tree().create_timer(dash_duration).timeout
	is_dashing = false
	can_damage_on_dash = false
	
	# Disable dash collision
	if dash_collision:
		dash_collision.set_deferred("disabled", true)

func start_surprise_dash(direction: Vector2) -> void:
	show_warning_indicator(0.25)  
	await get_tree().create_timer(0.2).timeout  
	
	is_dashing = true
	dash_timer = dash_cooldown * 0.7
	
	# Aim higher
	var target_vec = direction
	if player:
		target_vec = global_position.direction_to(player.global_position + Vector2(0, -20))
		
	dash_direction = target_vec.normalized()
	dash_type = "surprise"
	can_damage_on_dash = true
	trace_timer = 0.0
	
	if dash_collision:
		dash_collision.set_deferred("disabled", false)
	
	play_sound(DASH_SOUND, -10.0) # Sound Trigger
	_play_animation("dash")
	
	await get_tree().create_timer(dash_duration * 0.8).timeout
	is_dashing = false
	can_damage_on_dash = false
	
	if dash_collision:
		dash_collision.set_deferred("disabled", true)

func start_charge_dash(direction: Vector2) -> void:
	is_charging = true
	
	# Aim setup
	var target_vec = direction
	if player:
		target_vec = global_position.direction_to(player.global_position + Vector2(0, -20))
	dash_direction = target_vec.normalized()
	
	dash_type = "charge"
	velocity = Vector2.ZERO
	
	_play_animation("charge")
	
	show_warning_indicator(charge_dash_telegraph)
	var target_dest = global_position + (target_vec * dash_distance * 1.5)
	show_aim_line(target_dest, charge_dash_telegraph)
	
	await get_tree().create_timer(charge_dash_telegraph).timeout
	
	is_charging = false
	is_dashing = true
	dash_timer = dash_cooldown
	can_damage_on_dash = true
	trace_timer = 0.0
	
	if dash_collision:
		dash_collision.set_deferred("disabled", false)
	
	play_sound(DASH_SOUND, -10.0) # Sound Trigger
	_play_animation("dash")
	await get_tree().create_timer(dash_duration * 1.2).timeout
	
	is_dashing = false
	can_damage_on_dash = false
	
	if dash_collision:
		dash_collision.set_deferred("disabled", true)

func start_multi_dash(initial_direction: Vector2) -> void:
	dashes_remaining = multi_dash_count
	dash_timer = dash_cooldown * 1.5
	dash_type = "multi"
	
	while dashes_remaining > 0:
		if player:
			# TARGETING FIX
			dash_direction = global_position.direction_to(player.global_position + Vector2(0, -20)).normalized()
		else:
			dash_direction = initial_direction.normalized()
		
		show_warning_indicator(0.3)  
		await get_tree().create_timer(0.25).timeout  
		
		is_dashing = true
		can_damage_on_dash = true
		trace_timer = 0.0
		
		if dash_collision:
			dash_collision.set_deferred("disabled", false)
		
		play_sound(DASH_SOUND, -10.0) # Sound Trigger
		_play_animation("dash")
		
		await get_tree().create_timer(dash_duration * 0.6).timeout
		
		is_dashing = false
		can_damage_on_dash = false
		if dash_collision:
			dash_collision.set_deferred("disabled", true)
			
		dashes_remaining -= 1
		
		if dashes_remaining > 0:
			velocity = Vector2.ZERO
			await get_tree().create_timer(multi_dash_delay).timeout

# --- ATTACK FUNCTIONS ---

func start_attack() -> void:
	is_attacking = true
	attack_timer = attack_cooldown
	velocity = Vector2.ZERO
	
	if player:
		last_attack_direction = global_position.direction_to(player.global_position)
	
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(1.15, 0.85), attack_anticipation).set_trans(Tween.TRANS_QUAD)
	
	_play_animation("idle")  
	show_warning_indicator(attack_telegraph_time)
	
	await get_tree().create_timer(attack_anticipation).timeout
	
	play_sound(SWING_SOUND, -10.0) # Sound Trigger
	_play_animation("attack")
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(0.9, 1.2), 0.05)
		tween.tween_property(animated_sprite, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BOUNCE)
	
	await get_tree().create_timer(attack_telegraph_time - attack_anticipation).timeout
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
			print("Boss attacked player for ", attack_damage, " damage")
		
		if player.has_method("apply_knockback"):
			player.apply_knockback(last_attack_direction * 200)

func _process_charging(_delta: float) -> void:
	velocity = Vector2.ZERO

func _process_attack(_delta: float) -> void:
	velocity = Vector2.ZERO

func _process_pause(_delta: float) -> void:
	velocity = Vector2.ZERO

func _process_dash(_delta: float) -> void:
	var current_speed = dash_speed
	match dash_type:
		"surprise": 
			current_speed = surprise_dash_speed
		"charge": 
			current_speed = charge_dash_speed
		"multi": 
			current_speed = dash_speed * 1.2
	
	velocity = dash_direction * current_speed
	
	# === CHANGED DASH DAMAGE LOGIC ===
	# Now uses strict manual distance check since we have a dedicated collider visually,
	# but for logic, explicit distance is safer for a boss dash.
	if can_damage_on_dash and player:
		var distance = global_position.distance_to(player.global_position)
		# Use a tight radius for dash impact
		if distance < 60: 
			hit_player_with_dash()
	
	if trace_timer <= 0:
		_spawn_dash_trace()
		trace_timer = trace_interval

func hit_player_with_dash() -> void:
	if not can_damage_on_dash or not player: 
		return
	
	can_damage_on_dash = false
	
	var damage = dash_contact_damage
	if dash_type == "charge": 
		damage *= 1.5
	
	if player.has_method("take_damage"):
		player.take_damage(damage)
		print("Boss dash hit player for ", damage, " damage")
	
	if player.has_method("apply_knockback"):
		player.apply_knockback(dash_direction * 300)

# --- DAMAGE & DEATH ---

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	# 1. Check for invulnerability flag
	if is_dead or is_invulnerable:
		return
	
	# 2. Apply damage
	health -= amount
	play_sound(GOT_HURT, -5.0) # Sound Trigger
	print("Boss Health: ", health, "/", max_health)
	
	if knockback != Vector2.ZERO:
		position += knockback * 0.1
	
	if health <= 0:
		die()
		return

	# 3. Activate Invulnerability
	is_invulnerable = true
	
	# 4. Visual Feedback (Flash Red)
	if animated_sprite:
		var tween = create_tween()
		# Flash Red instantly
		tween.tween_property(animated_sprite, "modulate", Color(1, 0.3, 0.3), 0.1)
		# Return to normal white
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)
		# (Optional) You can loop a transparency flash here if you want more feedback
		
	# 5. Wait for the duration, then reset flag
	await get_tree().create_timer(invulnerability_duration).timeout
	is_invulnerable = false

func die() -> void:
	if is_dead:
		return
		
	is_dead = true
	
	# 1. Stop all AI logic
	is_attacking = false
	is_dashing = false
	is_charging = false
	is_pausing = false
	velocity = Vector2.ZERO
	
	# 2. Hide UI
	if warning_icon: warning_icon.visible = false
	if aim_line: aim_line.visible = false
	
	# 3. Disable Logic & Hitboxes
	if hitbox_area: hitbox_area.set_deferred("monitoring", false)
	if dash_collision: dash_collision.set_deferred("disabled", true)
	
	# Enable collision so he can hit the floor
	set_collision_mask_value(1, true) 
	
	# --- FALL TO GROUND LOGIC ---
	print("Boss falling to death...")
	var fall_timer = 2.0 
	
	while not is_on_floor() and fall_timer > 0:
		velocity.y += 1600.0 * get_process_delta_time()
		velocity.x = 0 
		move_and_slide()
		fall_timer -= get_process_delta_time()
		await get_tree().process_frame
		
	print("Boss hit ground.")
	
	# --- HEIGHT FIX: Pop him up slightly so he isn't buried ---
	position.y -= 15.0
	
	# 4. Now disable physics completely
	set_physics_process(false)
	set_collision_layer_value(1, false) 
	set_collision_mask_value(1, false)
	
	# 5. Play Animation
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color(1, 0.3, 0.3), 0.1)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)
		
		_play_animation("die")
		
		# Wait for animation to finish before spawning skill point
		await animated_sprite.animation_finished
	else:
		await get_tree().create_timer(1.0).timeout
	
	# 6. Spawn Skill Point
	_spawn_skill_point()
	
	# 7. Wait 3 seconds then change scene
	await get_tree().create_timer(10.0).timeout
	
	# Load Level 2 (boss will be freed automatically when scene changes)
	get_tree().change_scene_to_file("res://Scenes/levels/level_3.tscn")

func _spawn_skill_point() -> void:
	"""Spawn a collectible skill point at death location"""
	if not drop_skill_point_on_death:
		print("⚠️ Skill point drop disabled")
		return
	
	var skill_point = SKILL_POINT_SCENE.instantiate()
	
	# Get parent node (usually the level/world)
	var parent = get_parent()
	if not parent:
		push_error("Boss has no parent node to spawn skill point into!")
		skill_point.queue_free()
		return
	
	# Position the skill point above where boss died
	skill_point.global_position = global_position + skill_point_spawn_offset
	
	# Add to scene
	parent.call_deferred("add_child", skill_point)
	
	print("✨ Skill point spawned at: ", skill_point.global_position + skill_point_spawn_offset)

func _play_animation(anim_name: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	
	if animated_sprite.sprite_frames.has_animation(anim_name):
		if animated_sprite.animation != anim_name:
			animated_sprite.play(anim_name)
	elif anim_name != "idle":
		if animated_sprite.sprite_frames.has_animation("idle"):
			animated_sprite.play("idle")

func _spawn_dash_trace() -> void:
	if not animated_sprite:
		return
	
	var trace = AnimatedSprite2D.new()
	trace.sprite_frames = animated_sprite.sprite_frames
	trace.animation = animated_sprite.animation
	trace.frame = animated_sprite.frame
	trace.scale = animated_sprite.scale
	trace.rotation = animated_sprite.rotation
	trace.offset = animated_sprite.offset
	trace.flip_h = animated_sprite.flip_h
	trace.global_position = global_position
	
	var color = Color(1, 1, 1, 0.5)
	match dash_type:
		"surprise": 
			color = Color(1.0, 0.3, 0.3, 0.6)
		"charge": 
			color = Color(1.0, 0.8, 0.2, 0.7)
		"multi": 
			color = Color(0.5, 0.5, 1.0, 0.5)
	
	trace.modulate = color
	trace.z_index = z_index - 1
	
	get_parent().add_child(trace)
	
	var tween = create_tween()
	tween.tween_property(trace, "modulate:a", 0.0, 0.4)
	tween.tween_callback(trace.queue_free)

# --- AUDIO ---
func play_sound(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null: return
	
	var sfx_player = AudioStreamPlayer.new()
	sfx_player.stream = stream
	sfx_player.volume_db = volume_db
	add_child(sfx_player)
	sfx_player.play()
	
	await sfx_player.finished
	sfx_player.queue_free()
