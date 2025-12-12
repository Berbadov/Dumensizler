extends Control

@onready var main_buttons: VBoxContainer = $MainButtons
@onready var SettingsUI: Control = $SettingsMenu
var SettingsOpen = false

func  _ready() -> void:
	$MainButtons/PlayButton.grab_focus()
	$MainMenuMusic.play()

func _on_play_button_pressed() -> void:
	playButtonClickSound()
	get_tree().change_scene_to_file("res://Scenes/levels/level_1.tscn")

func _on_options_button_pressed() -> void:
	SettingsUI.visible = true
	SettingsOpen = true
	disableMenuButtons()
	$SettingsMenu/SettingsCloseButton.grab_focus()
	playButtonClickSound()
	
func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_settings_close_button_pressed() -> void:
	SettingsUI.visible = false
	SettingsOpen = false
	enableMenuButtons()
	$MainButtons/OptionsButton.grab_focus()
	playButtonClickSound()
	
func disableMenuButtons():
	for node in main_buttons.get_children():
		if node is Button:
			node.disabled = true

func enableMenuButtons():
	for node in main_buttons.get_children():
		if node is Button:
			node.disabled = false

func playButtonClickSound():
	$ButtonClickSound.play()
