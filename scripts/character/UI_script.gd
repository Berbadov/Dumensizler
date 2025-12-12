extends Control

var char_health = 100

func _ready() -> void:
	$HealthIcon.texture = preload("res://Graphics/Sprites/icon.svg")

func _process(_delta: float) -> void:
	if char_health == 100:
		$HealthIcon.texture = preload("res://Graphics/Sprites/icon.svg")
