extends Control
const menu_scene = preload("res://Scenes/EscapeMenu.tscn")
var menu_instance = null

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
