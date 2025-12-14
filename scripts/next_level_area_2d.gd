extends Area2D

func _process(delta):
	# 1. Try to find the Boss node among siblings
	var boss = get_parent().get_node_or_null("Boss")
	var player = get_parent().get_node_or_null("Player")
	
	# 2. Check if player is touching the door
	var player_in_door = false
	for body in get_overlapping_bodies():
		if body == player:  # Fixed: Compare node objects, not string with object
			player_in_door = true
			break  # No need to keep checking once we found the player
			
	# 3. Logic: If Boss is gone (null) AND Player is here
	if boss == null and player_in_door:
		$Label.text = "E'ye basarak 2.Bölüme git"
		$Label.visible = true
		
		if Input.is_action_just_pressed("interact"):  # Make sure "interact" is defined in Input Map
			get_tree().change_scene_to_file("res://Scenes/levels/level_2.tscn")
	else:
		$Label.visible = false
