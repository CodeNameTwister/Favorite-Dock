@tool
extends Tree
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
#	https://github.com/CodeNameTwister/Favorite-Dock
#
#	Favorite-Dock addon for godot 4
#	author:		"Twister"
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

func _ready() -> void:
	select_mode = SELECT_MULTI

func _get_drag_data(at_position: Vector2) -> Variant:
	var hovered_item : TreeItem = get_item_at_position(at_position)
	if hovered_item == null:
		return null

	if not hovered_item.is_selected(0):
		deselect_all()
		hovered_item.select(0)

	var items : Array[TreeItem] = []
	var current : TreeItem = get_next_selected(null)
	var files : PackedStringArray = []
	
	while current != null:
		items.append(current)
		current = get_next_selected(current)

	for item : TreeItem in items:
		var path : String = str(item.get_metadata(0))
		
		if path.is_empty():
			return
		elif path.begins_with("res://") and path not in files:
			files.append(path)

	var vbox : VBoxContainer = VBoxContainer.new()
	vbox.set(&"theme_override_constants/separation", 0)
	for _current : TreeItem in items:
		var preview : Button = Button.new()
		preview.text = _current.get_text(0)
		preview.icon = _current.get_icon(0)
		preview.flat = true
		vbox.add_child(preview)

	drop_mode_flags = DROP_MODE_ON_ITEM | DROP_MODE_INBETWEEN
	
	set_drag_preview(vbox)
	return {
		"type": "files",
		"files": files,
	}

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if !data is Dictionary or data.get("type") != "files":
		return false

	return get_item_at_position(at_position) != null

func _drop_data(at_position: Vector2, data: Variant) -> void:
	var target_item : TreeItem = get_item_at_position(at_position)
	
	if target_item == null:
		return
		
	var section : int = get_drop_section_at_position(at_position)
	var target_path : String = str(target_item.get_metadata(0))
	
	if target_path.is_empty():
		return

	var moved : bool = false
	var target_dir : String = target_path
	var files : PackedStringArray = data.get("files", PackedStringArray())
	
	if section != 0 and !DirAccess.dir_exists_absolute(target_path):
		target_dir = target_path.get_base_dir()

	for src_path in files:
		if not FileAccess.file_exists(src_path):
			continue
			
		var dest_path : String = target_dir.path_join(src_path.get_file())
		if src_path == dest_path:
			continue
		elif DirAccess.rename_absolute(src_path, dest_path) == OK:
			moved = true

	if moved:
		EditorInterface.get_resource_filesystem().scan()
		EditorInterface.get_file_system_dock().navigate_to_path(target_dir)
