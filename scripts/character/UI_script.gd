extends Control
const menu_scene = preload("res://Scenes/EscapeMenu.tscn")
var menu_instance = null

var char_health = 100

func _ready() -> void:
	$HealthIcon.texture = preload("res://Graphics/Sprites/icon.svg")

func _process(_delta: float) -> void:
	if char_health == 100:
		$HealthIcon.texture = preload("res://Graphics/Sprites/icon.svg")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("EscapeMenu"):
		if menu_instance == null:
			menu_instance= menu_scene.instantiate()
			add_child(menu_instance)
			get_tree().paused = true
		else:
			menu_instance.queue_free()
			menu_instance = null
			get_tree().paused = false
