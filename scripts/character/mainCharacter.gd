extends CharacterBody2D


@export_group("Movement")
@export var speed = 220.0
@export var acceleration = 2500.0 
@export var friction = 1800.0  
@export var gravity = 1600.0
@export var terminal_velocity = 2000.0 # Çok hızlı düşmeyi engellemek için

# --- Jump Settings ---
@export_group("Jump")
@export var jump_force = -400.0
@export var max_jumps = 2
@export var jump_cut_height = 0.5 # Tuşu bırakınca hızın ne kadarı kesilecek (min jump)
@export var coyote_time = 0.1     # Boşluğa düştükten sonraki zıplama şansı (sn)
@export var jump_buffer_time = 0.1 # Yere değmeden basılan tuşu hatırlama (sn)

# --- Dash Settings ---
@export_group("Dash")
@export var dash_speed = 700.0
@export var dash_duration = 0.2
@export var dash_cooldown = 0.5

# --- Attack Settings ---
@export_group("Combat")
@export var attack_damage = 10.0
@export var attack_duration = 0.3
@export var attack_cooldown = 0.35
@export var attack_knockback = 200.0
@export var pogo_force = -500.0 # Aşağı saldırıda oyuncuyu yukarı fırlatma gücü

# --- Nodes ---
@onready var animated_sprite = $AnimatedSprite2D
@onready var attack_area = $AttackArea2D

# --- State Variables ---
var jumps_remaining = 0
var is_dashing = false
var can_dash = true
var is_attacking = false
var can_attack = true

# --- Timers (Code-based) ---
var coyote_timer = 0.0
var jump_buffer_timer = 0.0
var dash_timer = 0.0
var dash_cooldown_timer = 0.0
var attack_timer = 0.0
var attack_cooldown_timer = 0.0
var last_down_press_time = 0.0 # Pressing double "S" to descent from a platform
const DOUBLE_TAP_TIME = 0.25 # Çift vuruşun algılanacağı maksimum süre (saniye)

func _ready() -> void:
	add_to_group("player")
	if attack_area: attack_area.monitoring = false

func _physics_process(delta):
	# Timer Updates
	_handle_timers(delta)
	
	# Dash Logic (Priority 1)
	if is_dashing:
		_process_dash(delta)
		return # Dash sırasında diğer fizikleri iptal et
		
	# Input & State Management
	if Input.is_action_just_pressed("dash") and can_dash:
		_start_dash()
		return
		
	# Attack Logic
	if Input.is_action_just_pressed("attack") and can_attack:
		_start_attack()
		
	# Movement Logic
	_apply_gravity(delta)
	_handle_movement(delta)
	one_way_collision_down_movement()
	_handle_jump(delta)
	
	move_and_slide()
	
	# Visuals
	_update_animation()

# --- Core Mechanics ---

func _handle_timers(delta):
	# Cooldowns
	if not can_dash:
		dash_cooldown_timer -= delta
		if dash_cooldown_timer <= 0: can_dash = true
		
	if not can_attack:
		attack_cooldown_timer -= delta
		if attack_cooldown_timer <= 0: can_attack = true
	
	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0: _end_attack()
	
	# Jump Helpers
	if is_on_floor():
		coyote_timer = coyote_time
		jumps_remaining = max_jumps
	else:
		coyote_timer -= delta
		
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer -= delta

func _apply_gravity(delta):
	if not is_on_floor():
		velocity.y += gravity * delta
		velocity.y = min(velocity.y, terminal_velocity) # Terminal velocity

func _handle_movement(delta):
	var input_axis = Input.get_axis("left", "right")
	
	if input_axis != 0:
		velocity.x = move_toward(velocity.x, input_axis * speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)

func _handle_jump(delta):
	# Normal & Coyote Jump
	# Buffer varsa VE (yerdeysek VEYA coyote time içindeysek VEYA havada zıplama hakkımız varsa)
	if jump_buffer_timer > 0:
		if is_on_floor() or coyote_timer > 0:
			_perform_jump()
		elif jumps_remaining > 0 and jumps_remaining < max_jumps: # Double jump
			_perform_jump()
			
	# Variable Jump Height (Tuşu erken bırakırsan zıplamayı kes)
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut_height

func _perform_jump():
	velocity.y = jump_force
	jump_buffer_timer = 0 # Buffer'ı tüket
	coyote_timer = 0      # Coyote'yi tüket
	jumps_remaining -= 1

# --- Dash Logic ---

func _start_dash():
	is_dashing = true
	can_dash = false
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	
	# Dash yönünü belirle
	var input_x = Input.get_axis("left", "right")
	var dash_dir = Vector2.RIGHT
	if input_x != 0:
		dash_dir = Vector2(input_x, 0)
	else:
		dash_dir = Vector2.LEFT if animated_sprite.flip_h else Vector2.RIGHT
		
	velocity = dash_dir * dash_speed
	
	if is_attacking: _end_attack() # Dash atağı iptal eder

func _process_dash(delta):
	dash_timer -= delta
	if dash_timer <= 0:
		is_dashing = false
		velocity = Vector2.ZERO # Hareketi durdur

	move_and_slide() # Gravitysiz hareket

# --- Attack Logic ---

func _start_attack():
	is_attacking = true
	can_attack = false
	attack_timer = attack_duration
	attack_cooldown_timer = attack_cooldown
	
	if attack_area: 
		attack_area.monitoring = true
		
		# Yön ayarlama
		if Input.is_action_pressed("down") and not is_on_floor():
			attack_area.position.y = 20 # Hitbox'ı aşağı al (değer sprite'a göre değişir)
			attack_area.scale.x = 1
		else:
			attack_area.position.y = 0 # Merkeze al
			# Sağ/Sol flip logic update'de yapılıyor ama burada da emin olalım
			attack_area.scale.x = -1 if animated_sprite.flip_h else 1

	if animated_sprite.sprite_frames.has_animation("attack"):
		animated_sprite.play("attack")

func _end_attack():
	is_attacking = false
	if attack_area: 
		attack_area.monitoring = false
		attack_area.position.y = 0 # Reset pozisyon

# --- Visuals & Signals ---

func _update_animation():
	# Flip logic
	var input_axis = Input.get_axis("left", "right")
	if input_axis > 0: animated_sprite.flip_h = false
	elif input_axis < 0: animated_sprite.flip_h = true
	
	if is_attacking: return # Saldırı animasyonu öncelikli
	
	if is_dashing:
		if animated_sprite.sprite_frames.has_animation("dash"):
			animated_sprite.play("dash")
		return

	if not is_on_floor():
		if animated_sprite.sprite_frames.has_animation("jump"):
			animated_sprite.play("jump")
		return

	if input_axis != 0:
		animated_sprite.play("run")
	else:
		animated_sprite.play("idle")

# Sinyal bağlantısını editörden yapmayı unutma!
func _on_attack_area_2d_body_entered(body: Node2D) -> void:
	if body.has_method("take_damage"):
		var knockback_dir = global_position.direction_to(body.global_position)
		body.take_damage(attack_damage, knockback_dir * attack_knockback)
		
		# Pogo Effect (Hollow Knight Style)
		# Eğer aşağı saldırıyorsak ve bir şeye vurduysak oyuncuyu zıplat
		if Input.is_action_pressed("down") and not is_on_floor():
			velocity.y = pogo_force
			jumps_remaining = max_jumps # Pogo double jump'ı yeniler (opsiyonel)
			is_dashing = false # Pogo dash'i keser


func one_way_collision_down_movement():
	if Input.is_action_just_pressed("down") and is_on_floor():
		var current_time = Time.get_ticks_msec() / 1000.0
		if current_time - last_down_press_time < DOUBLE_TAP_TIME:
			# 1. Hızlı Çift Vuruş gerçekleşti, platformdan düşme işlemini yap
			global_position += Vector2(0, 2)
			
			# 2. Hareketi zorla güncelleme
			move_and_slide()
			
			# Çift vuruşu sıfırla, böylece yanlışlıkla üçlü vuruş olmaz
			last_down_press_time = 0.0 
		else:
			# İlk vuruş zamanını kaydet
			last_down_press_time = current_time
