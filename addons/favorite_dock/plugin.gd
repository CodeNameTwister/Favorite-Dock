@tool
extends EditorPlugin
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
#	https://github.com/CodeNameTwister/Favorite-Dock
#
#	Favorite-Dock addon for godot 4
#	author:		"Twister"
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
var dock : Control = null

func _enter_tree() -> void:
	var packed : PackedScene = load("res://addons/favorite_dock/scene/dock.tscn")
	dock = packed.instantiate()
	add_control_to_dock(EditorPlugin.DOCK_SLOT_LEFT_BL, dock)

func _save_external_data() -> void:
	if dock:
		dock.update()

func _exit_tree() -> void:
	if dock:
		remove_control_from_docks(dock)
