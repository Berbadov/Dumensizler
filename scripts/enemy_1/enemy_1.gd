extends CharacterBody2D

## Boss with visuals and better structure - FIXED

@export_group("Stats")
@export var max_health := 100.0
@export var move_speed := 120.0  # Reduced from 150
@export var dash_speed := 350.0  # Reduced from 500

@export_group("AI Behavior")
@export var decision_cooldown := 1.0  # Increased from 0.5
@export var attack_telegraph_time := 0.8  # Increased from 0.5
@export var keep_distance := 60.0
@export var aggression := 0.5  # Reduced from 0.7 

@export_group("Attack Settings")
@export var attack_damage := 15.0
@export var attack_range := 80.0
@export var attack_cooldown := 2.0  # Increased from 1.5
@export var attack_duration := 0.6  # Increased from 0.5

@export_group("Dash Settings")
@export var dash_distance := 250.0
@export var dash_cooldown := 4.0  # Increased from 3.0
@export var dash_duration := 0.4  # Increased from 0.3
@export var dash_contact_damage := 20.0 
@export var trace_interval := 0.05

@export_group("Enhanced Dash Types")
@export var surprise_dash_enabled := true
@export var surprise_dash_speed := 450.0  # Reduced from 700
@export var surprise_dash_chance := 0.2  # Reduced from 0.3

@export var charge_dash_enabled := true
@export var charge_dash_speed := 600.0  # Reduced from 900
@export var charge_dash_telegraph := 1.5  # Increased from 1.0
@export var charge_dash_chance := 0.2  # Reduced from 0.25

@export var multi_dash_enabled := true
@export var multi_dash_count := 2  # Reduced from 3
@export var multi_dash_delay := 0.3  # Increased from 0.15
@export var multi_dash_chance := 0.15  # Reduced from 0.2

@export_group("Nodes")
@export var warning_icon: Sprite2D
@export var aim_line: Line2D
@export var raycast: RayCast2D
@export var animated_sprite: AnimatedSprite2D
@export var hitbox_area: Area2D

@export_group("Personality")
@export var idle_pause_chance := 0.3  # Chance to pause and "observe" player
@export var idle_pause_duration := 1.5  # How long to pause
@export var attack_anticipation := 0.3  # Brief pause before attack for impact

# State variables
var player: Node2D
var health: float
var attack_timer := 0.0
var dash_timer := 0.0
var decision_timer := 0.0
var trace_timer := 0.0

var is_attacking := false
var is_dashing := false
var is_charging := false
var is_dead := false
var is_pausing := false  # New: for idle observation moments

var dash_direction := Vector2.ZERO
var dash_type := "normal"
var dashes_remaining := 0
var can_damage_on_dash := false
var last_attack_direction := Vector2.RIGHT  # Track attack direction

func _ready() -> void:
	health = max_health
	player = get_tree().get_first_node_in_group("player")
	
	# Auto-detect nodes if not assigned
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
	
	# Hide visual indicators
	if warning_icon: 
		warning_icon.visible = false
	if aim_line: 
		aim_line.visible = false
		aim_line.z_index = -1
	
	# Enable raycast if available
	if raycast:
		raycast.enabled = true
		raycast.collision_mask = 1  # Layer 1 for walls
	
	_play_animation("idle")
	
	# IMPORTANT: Verify collision setup to prevent sticking
	# Boss should have collision_layer set and collision_mask set
	# This prevents boss and player from overlapping

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	
	# Timer management
	if attack_timer > 0: 
		attack_timer -= delta
	if dash_timer > 0: 
		dash_timer -= delta
	if decision_timer > 0: 
		decision_timer -= delta
	if trace_timer > 0:
		trace_timer -= delta
	
	# Update raycast direction
	if player and raycast:
		raycast.target_position = to_local(player.global_position)
	
	# Always face the player (fixes attack direction issue)
	if player and animated_sprite and not is_dead:
		var direction_to_player = sign(player.global_position.x - global_position.x)
		if direction_to_player != 0:
			animated_sprite.flip_h = direction_to_player < 0
	
	# ANTI-STICK: Always maintain minimum distance from player
	if player and not is_dashing:
		var distance_to_player = global_position.distance_to(player.global_position)
		var min_separation = 40.0  # Minimum distance to maintain
		
		if distance_to_player < min_separation:
			# Push away from player
			var push_direction = global_position.direction_to(player.global_position)
			velocity = -push_direction * move_speed * 0.5
			# This will override the state's velocity if too close
	
	# State processing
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

func _process_ai(delta: float) -> void:
	if not player: 
		return
	
	var distance_to_player = global_position.distance_to(player.global_position)
	var direction = global_position.direction_to(player.global_position)
	
	# Check line of sight
	var can_see_player = true
	if raycast:
		raycast.force_raycast_update()
		if raycast.is_colliding():
			var collider = raycast.get_collider()
			if collider and not collider.is_in_group("player"):
				can_see_player = false

	# Decision making (more predictable pattern)
	if decision_timer <= 0 and can_see_player:
		decision_timer = decision_cooldown
		
		# Dash logic - more predictable ranges
		if dash_timer <= 0:
			# Close range: prefer surprise dash or normal attack
			if distance_to_player <= attack_range * 1.5:
				if surprise_dash_enabled and randf() < 0.4:  # More consistent
					start_surprise_dash(direction)
					return
			
			# Medium range: charge dash (more readable)
			elif distance_to_player > 150 and distance_to_player < 350:
				if charge_dash_enabled and randf() < 0.5:  # Higher chance, more predictable
					start_charge_dash(direction)
					return
				elif multi_dash_enabled and randf() < 0.3:
					start_multi_dash(direction)
					return
			
			# Long range: always charge dash (very predictable)
			elif distance_to_player > 250:
				if charge_dash_enabled:
					start_charge_dash(direction)
				else:
					start_dash(direction, "normal")
				return
		
		# Attack logic
		if attack_timer <= 0 and distance_to_player <= attack_range:
			start_attack()
			return
	
	# Movement behavior
	if distance_to_player > attack_range:
		velocity = direction * move_speed
		_play_animation("run")
	elif distance_to_player < keep_distance:
		velocity = -direction * move_speed * 0.7
		_play_animation("run")
	else:
		velocity = Vector2.ZERO
		_play_animation("idle")

# --- VISUAL TELEGRAPH FUNCTIONS ---

func show_warning_indicator(duration: float) -> void:
	if not warning_icon: 
		return
	
	# Position above boss's head
	warning_icon.position = Vector2(0, -50)  # 50 pixels above center
	warning_icon.visible = true
	warning_icon.scale = Vector2.ZERO
	warning_icon.modulate = Color.WHITE
	warning_icon.modulate.a = 1.0
	
	var tween = create_tween()
	tween.set_parallel(true)
	# Pop to reasonable size (not 1.5x, just 1.0x or smaller)
	tween.tween_property(warning_icon, "scale", Vector2(0.8, 0.8), 0.15).set_trans(Tween.TRANS_BACK)
	tween.tween_property(warning_icon, "modulate", Color(1, 0, 0), 0.15)
	tween.set_parallel(false)
	tween.tween_interval(duration * 0.5)
	tween.tween_property(warning_icon, "modulate:a", 0.0, duration * 0.4)
	tween.tween_callback(func(): warning_icon.visible = false)

func start_idle_pause() -> void:
	"""Boss pauses to observe player - Hollow Knight style personality"""
	is_pausing = true
	velocity = Vector2.ZERO
	_play_animation("idle")
	
	# Optional: slight head tilt or animation variation here
	if animated_sprite:
		var tween = create_tween()
		# Slight anticipation movement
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
	show_warning_indicator(0.5)  # Increased from 0.3
	await get_tree().create_timer(0.4).timeout  # Increased from 0.2
	
	is_dashing = true
	dash_timer = dash_cooldown
	dash_direction = direction.normalized()
	dash_type = type
	can_damage_on_dash = true
	trace_timer = 0.0
	_play_animation("dash")
	
	await get_tree().create_timer(dash_duration).timeout
	is_dashing = false
	can_damage_on_dash = false

func start_surprise_dash(direction: Vector2) -> void:
	show_warning_indicator(0.25)  # Increased from 0.1
	await get_tree().create_timer(0.2).timeout  # Increased from 0.05
	
	is_dashing = true
	dash_timer = dash_cooldown * 0.7
	dash_direction = direction.normalized()
	dash_type = "surprise"
	can_damage_on_dash = true
	trace_timer = 0.0
	_play_animation("dash")
	
	await get_tree().create_timer(dash_duration * 0.8).timeout
	is_dashing = false
	can_damage_on_dash = false

func start_charge_dash(direction: Vector2) -> void:
	is_charging = true
	dash_direction = direction.normalized()
	dash_type = "charge"
	velocity = Vector2.ZERO
	
	_play_animation("charge")
	
	# Visual indicators
	show_warning_indicator(charge_dash_telegraph)
	var target_dest = global_position + (direction * dash_distance * 1.5)
	show_aim_line(target_dest, charge_dash_telegraph)
	
	await get_tree().create_timer(charge_dash_telegraph).timeout
	
	is_charging = false
	is_dashing = true
	dash_timer = dash_cooldown
	can_damage_on_dash = true
	trace_timer = 0.0
	
	_play_animation("dash")
	await get_tree().create_timer(dash_duration * 1.2).timeout
	
	is_dashing = false
	can_damage_on_dash = false

func start_multi_dash(initial_direction: Vector2) -> void:
	dashes_remaining = multi_dash_count
	dash_timer = dash_cooldown * 1.5
	dash_type = "multi"
	
	while dashes_remaining > 0:
		# Update direction to player
		if player:
			dash_direction = global_position.direction_to(player.global_position).normalized()
		else:
			dash_direction = initial_direction.normalized()
		
		show_warning_indicator(0.3)  # Increased from 0.1
		await get_tree().create_timer(0.25).timeout  # Add warning delay
		
		is_dashing = true
		can_damage_on_dash = true
		trace_timer = 0.0
		_play_animation("dash")
		
		await get_tree().create_timer(dash_duration * 0.6).timeout
		
		is_dashing = false
		can_damage_on_dash = false
		dashes_remaining -= 1
		
		if dashes_remaining > 0:
			velocity = Vector2.ZERO
			await get_tree().create_timer(multi_dash_delay).timeout

# --- ATTACK FUNCTIONS ---

func start_attack() -> void:
	is_attacking = true
	attack_timer = attack_cooldown
	velocity = Vector2.ZERO
	
	# Store attack direction
	if player:
		last_attack_direction = global_position.direction_to(player.global_position)
	
	# Anticipation squat/windup (Hollow Knight style)
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(1.15, 0.85), attack_anticipation).set_trans(Tween.TRANS_QUAD)
	
	_play_animation("idle")  # Windup on idle
	show_warning_indicator(attack_telegraph_time)
	
	await get_tree().create_timer(attack_anticipation).timeout
	
	# Attack animation with impact
	_play_animation("attack")
	if animated_sprite:
		var tween = create_tween()
		# Quick stretch forward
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
		
		# Add knockback in the direction boss is facing
		if player.has_method("apply_knockback"):
			player.apply_knockback(last_attack_direction * 200)
		
		# Optional: Screen shake effect (add Camera2D to player and add shake method)
		# if player.has_method("camera_shake"):
		#     player.camera_shake(0.3, 10)

# --- PROCESS FUNCTIONS ---

func _process_charging(_delta: float) -> void:
	velocity = Vector2.ZERO
	
	# Add a charging "breathing" effect
	if animated_sprite:
		# You can add a subtle pulsing effect here if desired
		pass

func _process_attack(_delta: float) -> void:
	velocity = Vector2.ZERO

func _process_pause(_delta: float) -> void:
	# Boss stands still and "observes" the player
	velocity = Vector2.ZERO

func _process_dash(_delta: float) -> void:
	# Set speed based on dash type
	var current_speed = dash_speed
	match dash_type:
		"surprise": 
			current_speed = surprise_dash_speed
		"charge": 
			current_speed = charge_dash_speed
		"multi": 
			current_speed = dash_speed * 1.2
	
	velocity = dash_direction * current_speed
	
	# Damage detection using Area2D (recommended method)
	if can_damage_on_dash and hitbox_area:
		var overlapping_bodies = hitbox_area.get_overlapping_bodies()
		for body in overlapping_bodies:
			if body.is_in_group("player"):
				hit_player_with_dash()
				break
	# Fallback: distance-based collision (if Area2D not set up)
	elif can_damage_on_dash and player:
		var distance = global_position.distance_to(player.global_position)
		if distance < 50: 
			hit_player_with_dash()
	
	# Spawn dash trace effect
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
	
	# Apply knockback if player supports it
	if player.has_method("apply_knockback"):
		player.apply_knockback(dash_direction * 300)

# --- DAMAGE & DEATH ---

func take_damage(amount: float) -> void:
	if is_dead:
		return
	
	health -= amount
	print("Boss Health: ", health, "/", max_health)
	
	# Flash effect (optional)
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", Color(1, 0.3, 0.3), 0.1)
		tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)
	
	if health <= 0:
		die()

func die() -> void:
	if is_dead:
		return
		
	is_dead = true
	
	# Death animation with impact
	if animated_sprite:
		var tween = create_tween()
		# Dramatic death squash
		tween.tween_property(animated_sprite, "scale", Vector2(1.3, 0.7), 0.15)
		tween.tween_property(animated_sprite, "scale", Vector2(1.0, 1.0), 0.2)
	
	_play_animation("die")
	
	# Stop all ongoing actions
	is_attacking = false
	is_dashing = false
	is_charging = false
	is_pausing = false
	velocity = Vector2.ZERO
	
	# Hide visual elements
	if warning_icon:
		warning_icon.visible = false
	if aim_line:
		aim_line.visible = false
	
	# Disable collision
	set_physics_process(false)
	if hitbox_area:
		hitbox_area.monitoring = false
	
	await get_tree().create_timer(1.0).timeout
	queue_free()

# =============================================================================
# HOLLOW KNIGHT STYLE ENHANCEMENTS - Add these for more personality:
# =============================================================================
# 
# 1. AUDIO CUES:
#    - Add AudioStreamPlayer2D nodes for attack sounds, dash whoosh, footsteps
#    - Play sound at start of each attack: $AttackSound.play()
#    - Different sounds for different dash types
#
# 2. PARTICLE EFFECTS:
#    - Add GPUParticles2D for dash trails, attack impacts, charge buildup
#    - Emit particles during charge_dash telegraph
#    - Landing particles after dash
#
# 3. SCREEN SHAKE:
#    - Add camera shake on heavy attacks and charge dash impacts
#    - Player's Camera2D needs a shake function
#
# 4. MORE ANIMATIONS:
#    - Add "anticipation" frame before attacks (currently using scale)
#    - Add "recovery" animation after attacks
#    - Idle animation variations (breathing, looking around)
#
# 5. ADVANCED PATTERNS:
#    - Combo attacks: 3 quick slashes when player is close
#    - Roar/buff state at 50% health
#    - Enraged mode at low health (faster, more aggressive)
#
# 6. ENVIRONMENTAL INTERACTION:
#    - Dust particles when moving
#    - Impact effects when hitting walls during dash
#    - Crater/damage decal on ground slam attacks
#
# =============================================================================
# COLLISION SETUP TO PREVENT STICKING:
# =============================================================================
#
# The boss has built-in anti-stick logic, but proper collision setup is crucial:
#
# BOSS (CharacterBody2D):
#   CollisionShape2D:
#     - Collision Layer: Layer 2 (enemies)
#     - Collision Mask: Layers 1 (walls) + 4 (player)
#     This makes the boss:
#       ✓ Exist on layer 2 (other enemies can detect it)
#       ✓ Collide with walls (layer 1)
#       ✓ Collide with player (layer 4) - prevents overlap
#
# PLAYER (CharacterBody2D):
#   CollisionShape2D:
#     - Collision Layer: Layer 4 (player)
#     - Collision Mask: Layers 1 (walls) + 2 (enemies)
#     This makes the player:
#       ✓ Exist on layer 4
#       ✓ Collide with walls (layer 1)
#       ✓ Collide with boss (layer 2) - prevents overlap
#
# HitboxArea (Area2D) - for dealing damage:
#   CollisionShape2D:
#     - Collision Layer: Layer 3 (enemy attacks)
#     - Collision Mask: Layer 4 (player)
#     This makes the hitbox:
#       ✓ Only detect player
#       ✓ Not interfere with physical collision
#
# LAYER SUMMARY:
#   Layer 1: Walls/Environment (blocks everyone)
#   Layer 2: Enemies (boss physical body)
#   Layer 3: Enemy attacks (hitboxes only)
#   Layer 4: Player (physical body)
#
# If boss still sticks:
#   1. Check that both boss and player have collision_mask including each other
#   2. Verify CollisionShape2D is not disabled
#   3. Make sure collision shapes are appropriate size (not too large)
#   4. Increase min_separation value in _physics_process (currently 40.0)
#
# =============================================================================

# --- HELPER FUNCTIONS ---

func _play_animation(anim_name: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	
	if animated_sprite.sprite_frames.has_animation(anim_name):
		if animated_sprite.animation != anim_name:
			animated_sprite.play(anim_name)
	elif anim_name != "idle":
		# Fallback to idle if animation doesn't exist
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
	
	# Color based on dash type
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
