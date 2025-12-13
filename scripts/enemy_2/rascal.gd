extends CharacterBody2D

## Patrolling boss with shield and charge attacks - GODOT 4.5 COMPATIBLE

@export_group("Stats")
@export var max_health := 150.0
@export var patrol_speed := 60.0
@export var chase_speed := 90.0
@export var charge_speed := 250.0
@export var gravity := 980.0

@export_group("Patrol Behavior")
@export var patrol_point_a := Vector2(-200, 0)
@export var patrol_point_b := Vector2(200, 0)

@export_group("Detection")
@export var detection_range := 300.0
@export var lose_detection_delay := 3.0

@export_group("Shield Attack")
@export var shield_attack_damage := 20.0
@export var shield_windup_time := 0.5
@export var shield_attack_time := 0.3
@export var shield_recovery_time := 0.4
@export var shield_self_knockback := 30.0

@export_group("Shield Defense")
@export var shield_defense_range := 120.0
@export var shield_defense_duration := 2.0
@export var shield_defense_cooldown := 4.0
@export var counter_attack_damage := 25.0
@export var counter_attack_knockback := 200.0

@export_group("Charge Attack")
@export var charge_attack_range_min := 150.0
@export var charge_attack_range_max := 400.0
@export var charge_windup_time := 1.0
@export var charge_attack_damage := 30.0
@export var charge_cooldown := 5.0
@export var charge_wall_stun := 1.2
@export var charge_wall_bounce := 80.0
@export var charge_warning_color := Color(1.0, 0.3, 0.3, 0.6)
@export var charge_trace_width := 4.0

@export_group("Nodes")
@export var animated_sprite: AnimatedSprite2D
@export var detection_area: Area2D
@export var wall_raycast: RayCast2D
@export var attack_hitbox: Area2D  # IMPORTANT: This must be an Area2D child node
@export var warning_label: Label
@export var charge_line: Line2D
@export_group("Drops")
@export var ball_scene: PackedScene

@export_group("Rage Mode")
@export var rage_health_threshold := 0.4
@export var rage_speed_multiplier := 1.2
@export var rage_attack_speed_multiplier := 0.7
@export var rage_visual_tint := Color(1.2, 0.8, 0.8)

# State tracking
var player: Node2D
var health: float
var spawn_position: Vector2

# Sprite & Hitbox offset fix
var default_sprite_offset_x: float = 0.0
var default_hitbox_position_x: float = 40.0 # Default forward offset

# Patrol state
var patrol_target: Vector2
var is_patrolling := true

# Detection state
var player_detected := false
var player_in_range := false
var detection_lost_timer := 0.0

# Attack state
var is_attacking := false
var attack_phase := ""
var attack_timer := 0.0

var charge_direction := Vector2.ZERO
var charge_cooldown_timer := 0.0
var can_hit_with_attack := false

# Shield defense state
var shield_defense_cooldown_timer := 0.0
var is_blocking := false

# Gameplay enhancements
var is_enraged := false
var last_attack_direction := Vector2.ZERO

func _ready() -> void:
	health = max_health
	spawn_position = global_position

	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player = players[0]

	patrol_target = spawn_position + patrol_point_b

	# --- Auto-Find Nodes ---
	if not animated_sprite: animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not detection_area: detection_area = get_node_or_null("DetectionArea2D")
	if not wall_raycast: wall_raycast = get_node_or_null("WallRayCast2D")
	if not attack_hitbox: attack_hitbox = get_node_or_null("AttackHitbox")
	
	# --- Setup Sprite Offset ---
	if animated_sprite:
		default_sprite_offset_x = animated_sprite.position.x
	
	# --- Setup Hitbox Logic (Robust Fix) ---
	if attack_hitbox:
		# Capture original position (assuming it's placed in front of boss in editor)
		default_hitbox_position_x = attack_hitbox.position.x
		if default_hitbox_position_x == 0: default_hitbox_position_x = 40.0 # Fallback
		
		# Ensure Hitbox scans for player - match player's collision layer if available
		if player:
			# Use player's collision layer so the area correctly detects the player
			attack_hitbox.collision_mask = player.collision_layer
		else:
			# Fallback: detect layer 1 by default (most players use layer 1)
			attack_hitbox.collision_mask = 1
		print("Debug: Attack hitbox collision_mask set to:", attack_hitbox.collision_mask)
		# Allow other objects to detect this area as well
		attack_hitbox.monitorable = true
		attack_hitbox.monitoring = true
		
		# FAILSAFE: If you forgot to add a CollisionShape2D to the AttackHitbox, add one now.
		if attack_hitbox.get_child_count() == 0:
			var shape = CollisionShape2D.new()
			var rect = RectangleShape2D.new()
			rect.size = Vector2(80, 80) # Default hit area size
			shape.shape = rect
			attack_hitbox.add_child(shape)
			print("Debug: Auto-generated CollisionShape for AttackHitbox")

		# Connect a signal to the hitbox so we reliably detect overlap entries
		if not attack_hitbox.body_entered.is_connected(_on_attack_hitbox_body_entered):
			attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)
	
	# --- UI Setup ---
	if not warning_label:
		warning_label = Label.new()
		warning_label.text = "!"
		warning_label.add_theme_font_size_override("font_size", 48)
		warning_label.add_theme_color_override("font_color", Color(1, 0, 0))
		warning_label.add_theme_color_override("font_outline_color", Color(1, 1, 0))
		warning_label.add_theme_constant_override("outline_size", 4)
		warning_label.position = Vector2(-12, -80)
		warning_label.visible = false
		add_child(warning_label)
	
	if not charge_line:
		charge_line = Line2D.new()
		charge_line.width = charge_trace_width
		charge_line.default_color = charge_warning_color
		charge_line.visible = false
		add_child(charge_line)

	if detection_area:
		if not detection_area.body_entered.is_connected(_on_detection_entered):
			detection_area.body_entered.connect(_on_detection_entered)
		if not detection_area.body_exited.is_connected(_on_detection_exited):
			detection_area.body_exited.connect(_on_detection_exited)

	if wall_raycast:
		wall_raycast.enabled = true
		wall_raycast.target_position = Vector2(25, 0)
		wall_raycast.collision_mask = 1

	if animated_sprite and animated_sprite.sprite_frames:
		_play_animation("walk")

	# --- Default Ball Scene Fallback ---
	if not ball_scene:
		var path = "res://Scenes/Items/Ball.tscn"
		if ResourceLoader.exists(path):
			ball_scene = load(path)

func _physics_process(delta: float) -> void:
	if health <= 0: return

	# Gravity
	if not is_on_floor(): velocity.y += gravity * delta
	else: velocity.y = 0

	# Rage Mode Check
	if not is_enraged and health <= max_health * rage_health_threshold:
		_activate_rage_mode()

	# Timers
	if charge_cooldown_timer > 0: charge_cooldown_timer -= delta
	if shield_defense_cooldown_timer > 0: shield_defense_cooldown_timer -= delta
	if attack_timer > 0: attack_timer -= delta

	_update_detection(delta)
	
	# Visual Debug: Draw the hitbox every frame so you can see it
	queue_redraw()

	# Direction Logic (Only change facing when not attacking)
	if velocity.x != 0 and not is_attacking:
		_set_facing(velocity.x < 0)

	# State Machine
	if is_attacking:
		_process_attack_phases(delta)
	elif player_detected and player:
		_process_combat(delta)
	else:
		_process_patrol(delta)

	move_and_slide()
	
	# === ROBUST CHARGE HIT DETECTION ===
	# We check every physics frame if the player is inside the Hitbox
	if is_attacking and attack_phase == "charging" and can_hit_with_attack:
		_check_hitbox_collision()

# === CRITICAL FIX: Sync Sprite and Hitbox Direction ===
func _set_facing(facing_left: bool) -> void:
	if animated_sprite:
		animated_sprite.flip_h = facing_left
		# Fix Sprite Teleport (Offset)
		if facing_left:
			animated_sprite.position.x = -default_sprite_offset_x
		else:
			animated_sprite.position.x = default_sprite_offset_x

	# Fix Hitbox Direction (So attacks don't land behind the boss)
	if attack_hitbox:
		if facing_left:
			# If default was positive (right), negative is left
			attack_hitbox.position.x = -abs(default_hitbox_position_x)
		else:
			attack_hitbox.position.x = abs(default_hitbox_position_x)

# === COLLISION CHECKER ===
func _check_hitbox_collision() -> void:
	if not attack_hitbox: return
	if not can_hit_with_attack: return
	
	# Get all bodies inside the hitbox area right now
	var bodies = attack_hitbox.get_overlapping_bodies()
	if Engine.is_editor_hint() == false:
		print("Debug: _check_hitbox_collision found", bodies.size(), "bodies")
	for body in bodies:
		if body.is_in_group("player") or body == player:
			# Hit detected!
			if attack_phase == "charging":
				_hit_player_with_charge()
			elif attack_phase == "shield_active" or attack_phase == "shield_defense":
				_perform_shield_hit()
			break


func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	# Robust body entered handler for the attack hitbox
	if body == self:
		return
	if not is_attacking or not can_hit_with_attack:
		return
	if body.is_in_group("player") or body == player:
		if attack_phase == "charging":
			print("Debug: charge hit via body_entered")
			_hit_player_with_charge()
		elif attack_phase == "shield_active" or attack_phase == "shield_defense":
			print("Debug: shield hit via body_entered")
			_perform_shield_hit()

# === DETECTION ===
func _on_detection_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_range = true
		player_detected = true
		detection_lost_timer = 0.0

func _on_detection_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_in_range = false

func _update_detection(delta: float) -> void:
	if not player_in_range and player_detected:
		detection_lost_timer += delta
		if detection_lost_timer >= lose_detection_delay:
			player_detected = false
			is_patrolling = true
	else:
		detection_lost_timer = 0.0

# === PATROL ===
func _process_patrol(_delta: float) -> void:
	var direction = global_position.direction_to(patrol_target)
	var distance = global_position.distance_to(patrol_target)

	if distance < 10.0:
		if patrol_target.distance_to(spawn_position + patrol_point_a) < 10.0:
			patrol_target = spawn_position + patrol_point_b
		else:
			patrol_target = spawn_position + patrol_point_a

	var current_patrol_speed = patrol_speed * (1.15 if is_enraged else 1.0)
	velocity.x = direction.x * current_patrol_speed
	_play_animation("walk")

# === COMBAT ===
func _activate_rage_mode() -> void:
	is_enraged = true
	if animated_sprite:
		animated_sprite.modulate = rage_visual_tint
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(1.2, 1.2), 0.2)
		tween.tween_property(animated_sprite, "scale", Vector2(1.0, 1.0), 0.2)

func _process_combat(delta: float) -> void:
	if not player or is_attacking: return

	var distance = global_position.distance_to(player.global_position)
	var direction = global_position.direction_to(player.global_position)

	var current_chase_speed = chase_speed * (rage_speed_multiplier if is_enraged else 1.0)
	var effective_charge_cooldown = charge_cooldown_timer * (rage_attack_speed_multiplier if is_enraged else 1.0)

	# Decide Attack
	if distance <= shield_defense_range and shield_defense_cooldown_timer <= 0:
		if randf() < 0.5:
			_start_shield_defense()
			return
	
	# Attack Trigger Range (Distance check is fine for triggering, bad for hitting)
	if distance <= 100.0: # Hardcoded close range for shield trigger
		_start_shield_attack()
	elif distance >= charge_attack_range_min and distance <= charge_attack_range_max and effective_charge_cooldown <= 0:
		_start_charge_attack(direction)
	else:
		velocity.x = direction.x * current_chase_speed
		_play_animation("walk")

# === ATTACK PHASE SYSTEM ===
func _process_attack_phases(delta: float) -> void:
	match attack_phase:
		"shield_defense":
			velocity.x = 0
			is_blocking = true
			if attack_timer <= 0: _end_defense()
		
		"shield_windup":
			velocity.x = 0
			if attack_timer <= 0: _advance_to_shield_active()

		"shield_active":
			velocity.x = 0
			if attack_timer <= 0: _advance_to_shield_recovery()

		"shield_recovery":
			velocity.x = lerp(velocity.x, 0.0, delta * 5.0)
			if attack_timer <= 0: _end_attack()

		"charge_windup":
			velocity.x = 0
			_update_charge_warning()
			if attack_timer <= 0: _advance_to_charging()

		"charging":
			_process_charge_movement(delta)

		"charge_stun":
			velocity.x = lerp(velocity.x, 0.0, delta * 6.0)
			if attack_timer <= 0: _end_attack()

# --- Shield Logic ---
func _start_shield_attack() -> void:
	is_attacking = true
	attack_phase = "shield_windup"
	attack_timer = shield_windup_time
	velocity.x = 0
	if player:
		last_attack_direction = global_position.direction_to(player.global_position)
		_set_facing(last_attack_direction.x < 0)
	_play_animation("shield_attack")

func _advance_to_shield_active() -> void:
	attack_phase = "shield_active"
	attack_timer = shield_attack_time
	can_hit_with_attack = true
	
	# Check collision immediately when the active phase starts
	_check_hitbox_collision()

func _advance_to_shield_recovery() -> void:
	attack_phase = "shield_recovery"
	attack_timer = shield_recovery_time
	can_hit_with_attack = false
	velocity.x = -last_attack_direction.x * shield_self_knockback
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(0.9, 1.1), shield_recovery_time * 0.5)
		tween.tween_property(animated_sprite, "scale", Vector2(1.0, 1.0), shield_recovery_time * 0.5)
	_play_animation("walk")

func _start_shield_defense() -> void:
	is_attacking = true
	is_blocking = true
	attack_phase = "shield_defense"
	attack_timer = shield_defense_duration
	shield_defense_cooldown_timer = shield_defense_cooldown
	velocity.x = 0
	if player:
		last_attack_direction = global_position.direction_to(player.global_position)
		_set_facing(last_attack_direction.x < 0)
	_play_animation("shield_attack")
	if animated_sprite: animated_sprite.modulate = Color(0.8, 0.8, 1.2) if not is_enraged else Color(1.0, 0.7, 1.0)
	if warning_label:
		warning_label.text = "🛡"
		warning_label.visible = true

func _end_defense() -> void:
	is_blocking = false
	_hide_charge_warning()
	if warning_label: warning_label.text = "!"
	_end_attack()

func _trigger_counter_attack() -> void:
	is_blocking = false
	attack_phase = "shield_active"
	attack_timer = shield_attack_time * 0.5
	can_hit_with_attack = true
	_hide_charge_warning()
	if warning_label: warning_label.text = "!"
	if animated_sprite:
		animated_sprite.modulate = Color(1.5, 1.5, 0.5)
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate", rage_visual_tint if is_enraged else Color.WHITE, 0.3)
	
	# Counter logic uses same hitbox check
	_check_hitbox_collision()
	
	await get_tree().create_timer(shield_attack_time * 0.5).timeout
	if is_attacking and attack_phase == "shield_active":
		_end_attack()

# --- Detection Logic (Replaced Distance Check with Hitbox Check) ---
func _perform_shield_hit() -> void:
	# This function acts as the "Damage Dealer"
	if not player or not can_hit_with_attack: return

	# We rely on _check_hitbox_collision calling this, 
	# OR we call this and verify overlap again to be safe.
	if attack_hitbox.overlaps_body(player):
		var damage = shield_attack_damage * (1.3 if is_enraged else 1.0)
		if player.has_method("take_damage"): player.take_damage(damage)
		if player.has_method("apply_knockback"):
			var knockback_dir = global_position.direction_to(player.global_position)
			var knockback_force = 150 if not is_enraged else 200
			player.apply_knockback(knockback_dir * knockback_force)
		
		print("Debug: _perform_shield_hit: applying", damage, "damage to player")
		# Prevent multi-hits
		can_hit_with_attack = false

# --- Charge Logic ---
func _start_charge_attack(direction: Vector2) -> void:
	is_attacking = true
	attack_phase = "charge_windup"
	attack_timer = charge_windup_time
	charge_direction = direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	velocity.x = 0
	charge_cooldown_timer = charge_cooldown
	_set_facing(charge_direction.x < 0)
	_play_animation("charge_attack")
	if wall_raycast: wall_raycast.target_position = charge_direction * 25
	if warning_label: warning_label.visible = true
	if charge_line: charge_line.visible = true

func _update_charge_warning() -> void:
	if not charge_line or not charge_line.visible: return
	var start_pos = Vector2.ZERO
	var end_pos = charge_direction * 500
	if wall_raycast:
		wall_raycast.target_position = charge_direction * 500
		wall_raycast.force_raycast_update()
		if wall_raycast.is_colliding():
			end_pos = to_local(wall_raycast.get_collision_point())
	charge_line.clear_points()
	charge_line.add_point(start_pos)
	charge_line.add_point(end_pos)

func _hide_charge_warning() -> void:
	if warning_label: warning_label.visible = false
	if charge_line: charge_line.visible = false

func _advance_to_charging() -> void:
	attack_phase = "charging"
	can_hit_with_attack = true
	_hide_charge_warning()
	if animated_sprite and animated_sprite.sprite_frames:
		if animated_sprite.sprite_frames.has_animation("charge_attack"):
			var frame_count = animated_sprite.sprite_frames.get_frame_count("charge_attack")
			if frame_count > 0:
				animated_sprite.set_frame_and_progress(frame_count - 1, 0.0)
				animated_sprite.pause()

func _process_charge_movement(_delta: float) -> void:
	var current_charge_speed = charge_speed * (rage_speed_multiplier if is_enraged else 1.0)
	velocity.x = charge_direction.x * current_charge_speed

	if wall_raycast:
		wall_raycast.target_position = charge_direction * 25
		wall_raycast.force_raycast_update()
		if wall_raycast.is_colliding():
			_hit_wall()
			return
	
	# Note: Hit detection is now handled in _physics_process calling _check_hitbox_collision()

func _hit_player_with_charge() -> void:
	if not can_hit_with_attack or not player: return

	can_hit_with_attack = false
	velocity = Vector2.ZERO

	var damage = charge_attack_damage * (1.3 if is_enraged else 1.0)
	print("Debug: _hit_player_with_charge: applying", damage, "damage to player")
	if player.has_method("take_damage"): player.take_damage(damage)
	if player.has_method("apply_knockback"):
		var knockback_force = 400 if not is_enraged else 500
		player.apply_knockback(charge_direction * knockback_force)

	_end_attack()

func _hit_wall() -> void:
	attack_phase = "charge_stun"
	attack_timer = charge_wall_stun
	can_hit_with_attack = false
	velocity.x = -charge_direction.x * charge_wall_bounce
	if animated_sprite:
		animated_sprite.play("walk")
		var tween = create_tween()
		tween.tween_property(animated_sprite, "scale", Vector2(1.3, 0.8), 0.1)
		tween.tween_property(animated_sprite, "scale", Vector2(1.0, 1.0), 0.2).set_trans(Tween.TRANS_BOUNCE)

func _end_attack() -> void:
	is_attacking = false
	is_blocking = false
	attack_phase = ""
	attack_timer = 0.0
	can_hit_with_attack = false
	_hide_charge_warning()
	if animated_sprite:
		animated_sprite.modulate = rage_visual_tint if is_enraged else Color.WHITE
		animated_sprite.rotation_degrees = 0
		if not animated_sprite.is_playing(): animated_sprite.play("walk")

# === DAMAGE & DEATH ===
func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if health <= 0: return
	if attack_phase == "charging": return # Immune while charging
	
	if is_blocking and attack_phase == "shield_defense":
		_trigger_counter_attack()
		return
	
	if attack_phase == "charge_windup":
		_hide_charge_warning()
		_end_attack()

	var damage_multiplier = 1.0
	if attack_phase == "charge_stun": damage_multiplier = 1.5
	
	health -= amount * damage_multiplier
	if knockback != Vector2.ZERO and attack_phase != "charging": position += knockback * 0.05

	if animated_sprite:
		var flash_color = Color(1, 0.2, 0.2) if damage_multiplier > 1.0 else Color(1, 0.4, 0.4)
		var original_color = animated_sprite.modulate
		animated_sprite.modulate = flash_color
		await get_tree().create_timer(0.1).timeout
		if animated_sprite: animated_sprite.modulate = original_color

	if health <= 0: _die()

func _die() -> void:
	# Play death animation if available, otherwise fall back to walk fade
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("die"):
		_play_animation("die")
		await animated_sprite.animation_finished
	else:
		_play_animation("walk")
	is_attacking = false
	velocity.x = 0
	set_physics_process(false)
	_hide_charge_warning()
	_spawn_ball()
	if animated_sprite:
		var tween = create_tween()
		tween.tween_property(animated_sprite, "modulate:a", 0.0, 1.0)
		tween.tween_callback(queue_free)
	else:
		queue_free()

func _spawn_ball() -> void:
	if not ball_scene:
		print("Debug: No ball_scene assigned; not spawning ball")
		return
	var ball_instance = ball_scene.instantiate()
	if not ball_instance:
		print("Debug: ball_scene.instantiate() failed")
		return
	# Add to the same parent so scene coords are compatible
	var parent_node = get_parent() if get_parent() else get_tree().get_current_scene()
	parent_node.add_child(ball_instance)
	if ball_instance is Node2D:
		ball_instance.global_position = global_position
	print("Debug: Spawned Ball at:", global_position)

func _play_animation(anim_name: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames: return
	if animated_sprite.sprite_frames.has_animation(anim_name):
		if animated_sprite.animation != anim_name or not animated_sprite.is_playing():
			animated_sprite.play(anim_name)

# === DEBUG VISUALIZER ===
func _draw() -> void:
	if attack_hitbox:
		# Draw the detection box so you can see if it's hitting
		var color = Color(1, 0, 0, 0.3) if can_hit_with_attack else Color(0, 0, 1, 0.1)
		# Use position relative to parent
		var pos = attack_hitbox.position
		
		# Find the shape size to draw accurately
		var size = Vector2(80, 80)
		for child in attack_hitbox.get_children():
			if child is CollisionShape2D and child.shape is RectangleShape2D:
				size = child.shape.size
				
		# Draw rect centered on the hitbox node
		draw_rect(Rect2(pos - size/2, size), color)
