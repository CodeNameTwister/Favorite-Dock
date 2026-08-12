@tool
extends Control
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
#	https://github.com/CodeNameTwister/Favorite-Dock
#
#	Favorite-Dock addon for godot 4
#	author:		"Twister"
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
@export var tree : Tree

var fav_tree : Tree = null

var _chk : float = 0.0
var _col_cache : Dictionary = {}
var _dbg_path : String = ""
var _filter_by_global_scope : bool = true

var _hook_item : TreeItem = null
var _require_update : bool = true

const MAX_TREE : int = 2000
func clear() -> void:
	tree.clear()

## On item selection callback
func _select() -> void:
	var item : TreeItem = tree.get_selected()
	if item:
		var path : String = item.get_metadata(0)

		if FileAccess.file_exists(path):
			EditorInterface.select_file(path)
			_edit_path(path)
		elif DirAccess.dir_exists_absolute(path):
			_scroll_to_filesystem_folder(path)
		else:
			if _dbg_path == path:
				push_warning("Error on selection: ", path, " > not exist file/folder")
			else:
				_dbg_path = path
				var fl : String = (get_script() as Script).resource_path.get_basename()
				if !fl.is_empty():
					fl = fl.get_slice("/", max(0, fl.get_slice_count("/") - 3))
					if fl.length() > 2:
						print("[{0}] Inconsistent file/folder > {1}. refreshing list...".format([fl.capitalize(), path.get_file()]))
				update()
			return
		_dbg_path = ""

#region rescue_fav
func _n(n : Node) -> bool:
	if n is Tree:
		var t : TreeItem = (n.get_root())
		if null != t:
			t = t.get_first_child()
			if null != t:
				var txt : String = (t.get_text(0)).to_lower()
				if "fav" in txt or txt.ends_with(":") or txt.begins_with(":"):
					fav_tree = n
					return true
	for x in n.get_children():
		if _n(x): return true
	return false
#endregion

func _exit_tree() -> void:
	var fs : EditorFileSystem = EditorInterface.get_resource_filesystem()
	var dock : FileSystemDock = EditorInterface.get_file_system_dock()
	var vp : Viewport = Engine.get_main_loop().root
	if dock.files_moved.is_connected(_moved_callback):
		dock.files_moved.disconnect(_moved_callback)
	if dock.file_removed.is_connected(_remove_callback):
		dock.file_removed.disconnect(_remove_callback)
	if dock.folder_moved.is_connected(_moved_callback):
		dock.folder_moved.disconnect(_moved_callback)
	if dock.folder_removed.is_connected(_remove_callback):
		dock.folder_removed.disconnect(_remove_callback)
	if dock.folder_color_changed.is_connected(update):
		dock.folder_color_changed.disconnect(update)
	if fs.filesystem_changed.is_connected(update):
		fs.filesystem_changed.disconnect(update)
	if fav_tree.item_collapsed.is_connected(_on_collap):
		fav_tree.item_collapsed.disconnect(_on_collap)
	if vp.focus_entered.is_connected(_on_wnd):
		vp.focus_entered.disconnect(_on_wnd)
	if vp.focus_exited.is_connected(_out_wnd):
		vp.focus_exited.disconnect(_out_wnd)
	_save_cfg()
	_col_cache.clear()

## Tree callback
func _on_collap(i : TreeItem) -> void:
	var v : Variant = i.get_metadata(0)
	if v is String:
		if v.is_empty():return
		if _col_cache.has(v):
			_col_cache[v][1] = i.collapsed

func _map(from : TreeItem, to : TreeItem, only_colors : bool = false) -> void:
	if from == null:return
	_meta_map(from, to)

	var from_current : TreeItem = from.get_first_child()
	while null != from_current:
		var new_tree : TreeItem = _make(from_current, to)
		_map(from_current, new_tree, only_colors)
		from_current = from_current.get_next()

func _meta_map(from : TreeItem, to : TreeItem) -> void:
	if from == null:return
	var meta_data : String = str(from.get_metadata(0))
	to.set_metadata(0, meta_data)
	to.set_icon(0, from.get_icon(0))
	to.set_icon_modulate(0, from.get_icon_modulate(0))
	#to.set_custom_color(0, from.get_custom_color(0))
	if from.get_custom_bg_color(0) == Color.BLACK:
		to.clear_custom_bg_color(0)
	else:
		to.set_custom_bg_color(0, from.get_custom_bg_color(0))
	to.set_text(0, from.get_text(0))

	if !_col_cache.has(meta_data):
		_col_cache[meta_data] = [true, true]
	_col_cache[meta_data][0] = true
	to.collapsed = _col_cache[meta_data][1]

func _make(from : TreeItem, to : TreeItem) -> TreeItem:
	if from.get_metadata(0) == to.get_metadata(0):
		return to

	var child : TreeItem = to.get_first_child()
	while null != child:
		if from.get_metadata(0) == child.get_metadata(0):
			return child
		child = child.get_next()
	var new_child : TreeItem = to.create_child()
	_meta_map(from, new_child)
	return new_child

func _find(current_tree : Tree, to_find : Variant) -> TreeItem:

	var itry : int = 0
	var root : TreeItem = current_tree.get_root()
	var res : TreeItem = null
	var current : TreeItem = root.get_first_child()

	while null != current:
		var variant : Variant = current.get_metadata(0)
		if variant is String:
			if variant == "res://":
				res = current
				break
		current = current.get_next()
	if res:
		current = res.get_first_child()
		while null != current:
			var variant : Variant = current.get_metadata(0)
			if variant is String:
				if variant == to_find:
					return current
				elif to_find.begins_with(variant):
					itry += 1
					if itry > MAX_TREE:
						push_warning("[PLUGIN] Error, elements overflow!")
						break
					current = current.get_first_child()
					continue
			current = current.get_next()
	return null

func _scroll_to_filesystem_folder(path : String) -> void:
	var target : TreeItem = _find(fav_tree, path)
	if target == null:
		target = _find(fav_tree, path.trim_suffix("/") + "/")
	if target == null:
		push_warning("Can not find folder in FileSystem dock: ", path)
		return

	fav_tree.deselect_all()
	target.select(0)

	# A hidden item cannot be scrolled to without unfolding its ancestors.
	# Scroll to the nearest visible ancestor instead, preserving every fold state.
	var scroll_target : TreeItem = target
	var parent : TreeItem = target.get_parent()
	while parent != null:
		if parent.collapsed:
			scroll_target = parent
		parent = parent.get_parent()

	fav_tree.scroll_to_item(scroll_target, true)

func _explorer(dock_tree : Tree, current_tree : Tree, scoped : bool, only_colors: bool) -> void:
	var itry : int = 0
	var root : TreeItem = current_tree.get_root()
	var fav : TreeItem = null
	var res : TreeItem = null
	var current : TreeItem = root.get_first_child()

	while null != current:
		var variant : Variant = current.get_metadata(0)
		if variant is String:
			if variant == "Favorites":
				fav = current
				if res and fav:break
			elif variant == "res://":
				res = current
				if res and fav:break
		current = current.get_next()
	if fav and res:
		_hook_item = fav
		current = fav.get_first_child()

		root = dock_tree.get_root()
		if root == null:
			root = dock_tree.create_item()
			root.set_text(0, "res://")
		if scoped:
			_meta_map(fav, root)
			root.collapsed = false
			while null != current:
				var variant : Variant = current.get_metadata(0)
				if variant is String:
					var res_current : TreeItem = res.get_first_child()
					while null != res_current:
						var sub_variant : Variant = res_current.get_metadata(0)
						if sub_variant is String:
							if sub_variant == variant:
								var sub_root : TreeItem =_make(res_current, root)
								_map(res_current, sub_root, only_colors)
								break
							if variant.begins_with(sub_variant):
								itry += 1
								if itry > MAX_TREE:
									push_warning("[PLUGIN] Error, elements overflow!")
									break
								res_current = res_current.get_first_child()
								continue
						res_current = res_current.get_next()
				current = current.get_next()
		else:
			_meta_map(res, root)
			root.collapsed = false
			while null != current:
				var variant : Variant = current.get_metadata(0)
				if variant is String:
					var res_current : TreeItem = res.get_first_child()
					var sub_root : TreeItem = root
					while null != res_current:
						var sub_variant : Variant = res_current.get_metadata(0)
						if sub_variant is String:
							if sub_variant == variant:
								sub_root = _make(res_current, sub_root)
								_map(res_current, sub_root, only_colors)
								break
							if variant.begins_with(sub_variant):
								itry += 1
								if itry > MAX_TREE:
									push_warning("[PLUGIN] Error, elements overflow!")
									break
								sub_root = _make(res_current, sub_root)
								res_current = res_current.get_first_child()
								continue
						res_current = res_current.get_next()
				current = current.get_next()


## Refresh dock
func _update() -> void:
	clear()
	if !tree.item_collapsed.is_connected(_on_collap):
		tree.item_collapsed.connect(_on_collap)
	_explorer(tree, fav_tree, _filter_by_global_scope, false)
	for x : String in _col_cache.keys():
		if _col_cache[x][0] == false:
			_col_cache.erase(x)

#Update use physic process!
func _on_visibility_changed() -> void:
	if visible:
		var vp : Viewport = get_tree().root
		set_physics_process(vp != null and vp.has_focus())
		_update()

func update() -> void:
	_require_update = true

func _get_popup_commands(path : String = "") -> Popup:
	var fs : FileSystemDock = EditorInterface.get_file_system_dock()

	var scp : bool = false
	for x : Node in fs.get_children():
		if x is SplitContainer and x.get_child_count() > 1:
			var v : Variant = x.get_child(1)
			if v is VBoxContainer and v.visible == true:
				scp = true
				break

	if fs.get_child_count() > 0:
		var pops : Array[Popup] = []
		for p : Node in fs.get_children():
			if p is Popup:
				pops.append(p)
				if pops.size() > 1:
					break
		if pops.size() > 0:
			var is_file : bool = FileAccess.file_exists(path)
			if (!scp or !is_file) and pops.size() > 1:
				return pops[1]
			return pops[0]
	return null

func _get_pops() -> Array[Popup]:
	var pops : Array[Popup] = []
	var fs : FileSystemDock = EditorInterface.get_file_system_dock()
	if fs.get_child_count() > 0:
		var expect : int = 2
		for p : Node in fs.get_children():
			if p is Popup:
				pops.append(p)
				expect -= 1
				if expect < 1:break
	return pops

func _rmb_menu_init() -> void:
	if fav_tree:
		var pops : Array[Popup] = _get_pops()
		var res : TreeItem = fav_tree.get_root().get_first_child().get_next()
		fav_tree.set_selected(res,0)
		fav_tree.item_mouse_selected.emit(Vector2.ZERO, 2)
		for p : Popup in pops:
			if p.visible:
				p.hide()

## RMB Tree command
func _tree_item_mouse_selected(mouse_position: Vector2i, mouse_button_index: int) -> void:
	if mouse_button_index == 2:
		#TODO: RMB
		return
		var item : TreeItem = tree.get_selected()
		if item == null:return
		var path : String = item.get_metadata(0)

		path = path.trim_suffix("/")
		if DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
			EditorInterface.select_file(path)
			var vp : Viewport = get_viewport()
			if vp:
				mouse_position = vp.get_mouse_position()
			var popup : Popup = _get_popup_commands(path)
			var half : Vector2i = (popup.size/2)
			popup.position = (mouse_position - half - Vector2i(0, half.y/2))
			popup.show()

func _on_change_filter() -> void:
	_filter_by_global_scope = !_filter_by_global_scope
	_update()
	_update_gui()

func _update_gui() -> void:
	if _filter_by_global_scope:
		$TittleBox/Filter.modulate = Color.WHITE
	else:
		$TittleBox/Filter.modulate = Color.WEB_GREEN

func _on_wnd() -> void:set_physics_process(true)
func _out_wnd() -> void:set_physics_process(false)

func _button_clicked(item: TreeItem, column: int, id: int, mouse_button_index: int) -> void:
	fav_tree.button_clicked.emit(item, column, id, mouse_button_index)

func _cell_selected() -> void:
	fav_tree.cell_selected.emit()

func _check_propagated_to_item(item: TreeItem, column: int) -> void:
	fav_tree.check_propagated_to_item.emit(item, column)

func _column_title_clicked(column: int, mouse_button_index: int) -> void:
	fav_tree.column_title_clicked.emit(column, mouse_button_index)

func _custom_item_clicked(mouse_button_index: int) -> void:
	fav_tree.custom_item_clicked.emit(mouse_button_index)

func _custom_popup_edited(arrow_clicked: bool) -> void:
	fav_tree.custom_popup_edited.emit(arrow_clicked)

func _empty_clicked(click_position: Vector2, mouse_button_index: int) -> void:
	var vp : Viewport = get_viewport()
	if vp:
		click_position = vp.get_mouse_position()
	fav_tree.empty_clicked.emit(click_position, mouse_button_index)

func _item_collapsed(item: TreeItem) -> void:
	fav_tree.item_collapsed.emit(item)

func _item_edited() -> void:
	fav_tree.item_edited.emit()

func _item_icon_double_clicked() -> void:
	fav_tree.item_icon_double_clicked.emit()

func _item_mouse_selected(mouse_position: Vector2, mouse_button_index: int) -> void:
	var vp : Viewport = get_viewport()
	if vp:
		mouse_position = vp.get_mouse_position()
	var it : TreeItem = tree.get_next_selected(null)

	if it == null: return

	#var multi_select : bool = tree.get_next_selected(it) != null

	fav_tree.deselect_all()
	while null != it:
		var path : String = it.get_metadata(0)
		var tree_item : TreeItem = _find(fav_tree, path)
		if tree_item:
			tree_item.select(0)
		else:
			push_warning("Can not find! ", path)
			_require_update = true
			return
		it = tree.get_next_selected(it)

	#if multi_select:
		#fav_tree.item_mouse_selected.emit(mouse_position, mouse_button_index)
	#else:
	fav_tree.item_mouse_selected.emit(mouse_position, mouse_button_index)
	var pops : Array[Popup] = _get_pops()
	for p : Popup in pops:
		var half : Vector2 = p.size / 2.0
		p.position = mouse_position - Vector2(0, half.y + half.y / 6.0)

func _item_selected() -> void:
	fav_tree.item_selected.emit()

func _multi_selected(item: TreeItem, column: int, selected: bool) -> void:
	fav_tree.multi_selected.emit(item, column, selected)

func _nothing_selected() -> void:
	fav_tree.nothing_selected.emit()

func _reconnect(a : Tree) -> void:
	for _signal : Signal in [
		a.button_clicked, a.cell_selected, a.check_propagated_to_item,
		a.column_title_clicked, a.custom_item_clicked, a.custom_popup_edited,
		a.empty_clicked, a.item_collapsed, a.item_edited,
		a.item_icon_double_clicked, a.item_mouse_selected, a.item_selected,
		a.multi_selected, a.nothing_selected
		]:
		#TODO : RMB
		var _name : StringName = _signal.get_name()
		var method : String = str("_",_name)
		if has_method(method):
			a.connect(_name, Callable(self, method))
		#for cn : Dictionary in _signal.get_connections():
			#var callable : Callable = cn["callable"]
			#if !callable.is_valid():continue
			#if !b.is_connected(_name, callable):
				#b.connect(_name, callable)

func _load_cfg() -> void:
	if FileAccess.file_exists("user://editor/favorite_dock.cfg"):
		var cfg : ConfigFile = ConfigFile.new()
		cfg.load("user://editor/favorite_dock.cfg")
		_col_cache = cfg.get_value("cfg", "col", {})
		_filter_by_global_scope = cfg.get_value("cfg", "filter", true)
		if _col_cache.size() > 0:
			var check : Variant = _col_cache.values()[0]
			if (check is Array) and check.size() > 1:
				for k : Variant in _col_cache.keys():
					_col_cache[k][0] = false
		cfg = null

func _save_cfg() -> void:
	if !DirAccess.dir_exists_absolute("user://editor/"):
		DirAccess.make_dir_absolute("user://editor/")
	var cfg : ConfigFile = ConfigFile.new()
	cfg.set_value("cfg", "col", _col_cache)
	cfg.get_value("cfg", "filter", _filter_by_global_scope)
	cfg.save("user://editor/favorite_dock.cfg")
	cfg = null

func _ready() -> void:
	set_physics_process(false)
	var dock : FileSystemDock = EditorInterface.get_file_system_dock()
	_n(dock)
	if !fav_tree:
		push_error("[ERROR] Can not find favorites tree!")
		return

	_rmb_menu_init()

	if tree == null:
		tree = find_child("Tree")

	_load_cfg()

	tree.allow_reselect = true
	tree.allow_rmb_select = true
	tree.item_mouse_selected.connect(_tree_item_mouse_selected)
	tree.item_activated.connect(_select)
	tree.select_mode = Tree.SELECT_MULTI

	_reconnect(tree)

	# FAV ICON
	var tittle_icon : TextureRect = $TittleBox/FavText
	if tittle_icon:
		var def : Texture = EditorInterface.get_base_control().get_theme_icon("", "EditorIcons")
		var new_text : Texture = EditorInterface.get_base_control().get_theme_icon("Favorites", "EditorIcons")
		if def != new_text:
			tittle_icon.texture = new_text

	#Refresh button
	$TittleBox/Filter.pressed.connect(_on_change_filter)
	$TittleBox/Refresh.pressed.connect(_update)

	_update.call_deferred()

	#Util when used another type of dock slot
	visibility_changed.connect(_on_visibility_changed)

	var fs : EditorFileSystem = EditorInterface.get_resource_filesystem()
	dock.files_moved.connect(_moved_callback)
	dock.file_removed.connect(_remove_callback)
	dock.folder_moved.connect(_moved_callback)
	dock.folder_removed.connect(_remove_callback)
	dock.folder_color_changed.connect(update)
	fs.filesystem_changed.connect(update)

	var vp : Viewport = Engine.get_main_loop().root
	vp.focus_entered.connect(_on_wnd)
	vp.focus_exited.connect(_out_wnd)
	set_physics_process(has_focus())

	_update_gui()

func _moved_callback(a : String, b : String ) -> void:
	if a != b:
		if _col_cache.has(a):
			_col_cache[b] = _col_cache[a]
			_col_cache.erase(a)
	update()

func _remove_callback(path : String) -> void:
	if _col_cache.has(path):
		_col_cache.erase(path)
	update()

#region interactions
## Double click interaction
func _edit_path(asset_path: String) -> void:
	if _is_script(asset_path):
		var resource = ResourceLoader.load(asset_path) as Script
		EditorInterface.edit_script(resource)
	elif _is_scene(asset_path):
		var resource = ResourceLoader.load(asset_path)
		EditorInterface.edit_resource(resource)
		EditorInterface.open_scene_from_path(asset_path)
	else:
		var resource = ResourceLoader.load(asset_path)
		EditorInterface.edit_resource(resource)

func _is_script(asset_path: String) -> bool:
	var script_extensions : PackedStringArray = ["gd", "cs", "txt", "md", "json", "xml", "cfg", "ini", "shader", "hlsl", "glsl", "wgsl", "compute"]
	var extension : String = asset_path.get_extension()
	return (extension in script_extensions)

func _is_scene(asset_path: String) -> bool:
	return asset_path.get_extension().contains("tscn")
#endregion

func _physics_process(_delta: float) -> void:
	_chk += _delta
	if _chk < 0.35:return
	_chk = 0.0
	if !visible:
		set_physics_process(false)
		return
	if _require_update or !is_instance_valid(_hook_item):
		_require_update = false
		for k : Variant in _col_cache.keys():
			_col_cache[k][0] = false
		_update()
