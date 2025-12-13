extends Area2D

@export var health_restore := 25.0
@export var attack_increase := 0.0
@export var attack_boost_duration := 0.0
@export var permanent_attack_increase := false
@export var increase_max_health := 0.0
@export var permanent_max_health := false

@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	monitoring = true
	monitorable = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body: return
	if not body.is_in_group("player"): return

	print("Debug: Ball collected by", body.name)

	# Heal first
	if health_restore > 0:
		if body.has_method("heal"):
			body.heal(health_restore)
		elif body.has_method("take_damage"):
			# fallback: negative damage heals
			body.take_damage(-health_restore)

	# Attack increase
	if attack_increase != 0.0:
		if permanent_attack_increase or attack_boost_duration <= 0.0:
			if body.has_method("increase_attack_permanent"):
				body.increase_attack_permanent(attack_increase)
			elif body.has_property("attack_damage"):
				body.attack_damage += attack_increase
		else:
			if body.has_method("add_temporary_attack_boost"):
				body.add_temporary_attack_boost(attack_increase, attack_boost_duration)

	# Max health increase
	if increase_max_health != 0.0:
		if permanent_max_health or attack_boost_duration <= 0.0:
			if body.has_method("increase_max_health"):
				body.increase_max_health(increase_max_health, true)
			elif body.has_property("max_health"):
				body.max_health += increase_max_health
				body.current_health += increase_max_health
		else:
			# Temporary max health increase
			if body.has_method("increase_max_health"):
				body.increase_max_health(increase_max_health, false)

	# Queue free after collection
	queue_free()
