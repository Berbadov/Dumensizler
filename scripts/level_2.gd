extends Node2D
const BGMusic_Outside = preload("res://Audio/Music_Files/Level2Ambient.mp3")
const Boss_Music = preload("res://Audio/Music_Files/Level2Boss.mp3")

const TARGET_VOLUME = -30.0
const FADE_TIME = 1.5

var music_player = AudioStreamPlayer.new()

var boss_music_triggered = false

func _ready() -> void:
	add_child(music_player)
	music_player.stream = BGMusic_Outside
	
	music_player.volume_db = TARGET_VOLUME
	
	await get_tree().create_timer(1.0).timeout
	music_player.play()
	



func _on_music_trigger_body_entered(body: Node2D) -> void:
	print(body)
	if boss_music_triggered:
		return
	if body.name == "Main_Character":
		boss_music_triggered = true
		change_music()
		
func change_music():
	var tween = create_tween()
	tween.tween_property(music_player, "volume_db", -80.0, FADE_TIME)
	tween.tween_callback(swap_stream)
	tween.tween_property(music_player, "volume_db", TARGET_VOLUME, FADE_TIME)
	
func swap_stream():
	music_player.stop()
	music_player.stream = Boss_Music
	music_player.play()
