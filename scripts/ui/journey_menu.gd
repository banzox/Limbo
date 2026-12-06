class_name JourneyMenu
extends CanvasLayer

enum Page { HOME, PAUSE, SETTINGS, RESTART, COMPLETE }

const TITLE_FONT: Font = preload("res://assets/fonts/DejaVuSerif.ttf")
const LANDSCAPE: Texture2D = preload("res://assets/landscapes/forest.tres")
const INK: Color = Color("#e1dfd1")
const GOLD: Color = Color("#d7bc85")

@export var title_screen: bool = false

var page: Page = Page.HOME
var _root: Control
var _safe_content: Control
var _home_margin: MarginContainer
var _settings_scroll: ScrollContainer
var _settings_grid: GridContainer
var _pause_button: Button
var _primary: Button
var _ember_count: int = 0
var _ember_total: int = 0
var _theme: Theme


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = _make_theme()
	get_viewport().size_changed.connect(_layout_safe_area)
	GameManager.mobile_layout_changed.connect(_layout_safe_area)
	if title_screen:
		GameManager.set_state(GameManager.GameState.MENU)
		InputManager.set_input_blocked(true)
		AudioManager.start_level_ambience("title")
		AudioManager.set_tension(0.0)
		AudioManager.set_emotional_swell(0.55)
		_show_page(Page.HOME)
	else:
		_pause_button = _make_button("Ⅱ", pause_game)
		_pause_button.name = "Pause"
		_pause_button.visible = GameManager.state == GameManager.GameState.PLAYING
		_pause_button.tooltip_text = "Pause"
		_pause_button.custom_minimum_size = Vector2(64.0, 56.0)
		_pause_button.focus_mode = Control.FOCUS_NONE
		_pause_button.theme = _theme
		add_child(_pause_button)
		_pause_button.size = Vector2(64.0, 56.0)
		GameManager.state_changed.connect(_on_state_changed)
		_layout_safe_area()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_instance_valid(_pause_button):
		pause_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back.call_deferred()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_layout_safe_area.call_deferred()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause") or event.is_echo():
		return
	if _handle_back():
		get_viewport().set_input_as_handled()


func _handle_back() -> bool:
	if page == Page.SETTINGS or page == Page.RESTART:
		_show_page(Page.HOME if title_screen else Page.PAUSE)
	elif page == Page.PAUSE and is_instance_valid(_root):
		resume_game()
	elif not title_screen and GameManager.state == GameManager.GameState.PLAYING:
		pause_game()
	elif page == Page.COMPLETE:
		GameManager.open_title()
	else:
		return false
	return true


func pause_game() -> void:
	if not GameManager.can_pause():
		return
	InputManager.set_input_blocked(true)
	GameManager.set_state(GameManager.GameState.PAUSED)
	get_tree().paused = true
	_show_page(Page.PAUSE)


func resume_game() -> void:
	if GameManager.state != GameManager.GameState.PAUSED:
		return
	_remove_page()
	InputManager.set_input_blocked(false)
	get_tree().paused = false
	GameManager.set_state(GameManager.GameState.PLAYING)


func _retry_checkpoint() -> void:
	resume_game()
	GameManager.respawn_immediately()


func show_completion(embers: int, total: int) -> void:
	_ember_count = embers
	_ember_total = total
	InputManager.set_input_blocked(true)
	GameManager.set_state(GameManager.GameState.CUTSCENE)
	get_tree().paused = true
	_show_page(Page.COMPLETE)


func _show_page(next_page: Page) -> void:
	_remove_page()
	page = next_page
	_primary = null
	_root = Control.new()
	_root.name = "MenuPage"
	_root.theme = _theme
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if title_screen:
		_add_title_background()
	if not title_screen or next_page != Page.HOME:
		var shade: ColorRect = ColorRect.new()
		shade.color = Color(0.017, 0.027, 0.031, 0.45 if title_screen else 0.78)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_safe_content = Control.new()
	_safe_content.name = "SafeContent"
	_safe_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_safe_content)
	if next_page == Page.HOME:
		_build_home()
	else:
		_build_dialog(next_page)
	_layout_safe_area()
	if _primary != null and not DisplayServer.is_touchscreen_available():
		_primary.grab_focus()


func _layout_safe_area() -> void:
	var safe: Rect2 = ScreenLayout.safe_rect(get_viewport())
	if is_instance_valid(_pause_button):
		_pause_button.position = Vector2(safe.end.x - 90.0, safe.position.y + 24.0)
	if is_instance_valid(_safe_content):
		_safe_content.position = safe.position
		_safe_content.size = safe.size
	if is_instance_valid(_home_margin):
		_home_margin.add_theme_constant_override(&"margin_left", clampi(roundi(safe.size.x * 0.07), 20, 90))
	if is_instance_valid(_settings_scroll):
		_settings_scroll.custom_minimum_size.y = minf(
			_settings_grid.get_combined_minimum_size().y,
			maxf(80.0, safe.size.y - 198.0)
		)


func _add_title_background() -> void:
	var painting: TextureRect = TextureRect.new()
	painting.texture = LANDSCAPE
	painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	painting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(painting)
	painting.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vignette: Gradient = Gradient.new()
	vignette.colors = PackedColorArray([
		Color(0.017, 0.027, 0.031, 0.94),
		Color(0.017, 0.027, 0.031, 0.73),
		Color(0.017, 0.027, 0.031, 0.02),
	])
	vignette.offsets = PackedFloat32Array([0.0, 0.29, 0.76])
	var ramp: GradientTexture2D = GradientTexture2D.new()
	ramp.gradient = vignette
	ramp.width = 128
	ramp.height = 2
	ramp.fill_to = Vector2.RIGHT
	var shade: TextureRect = TextureRect.new()
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_home() -> void:
	_home_margin = MarginContainer.new()
	_home_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_content.add_child(_home_margin)
	_home_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var content: VBoxContainer = VBoxContainer.new()
	content.custom_minimum_size.x = 346.0
	content.add_theme_constant_override(&"separation", 14)
	content.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_home_margin.add_child(content)

	content.add_child(_make_label("UMBRA", 95, INK, TITLE_FONT))
	content.add_child(_make_label("T O W A R D   T H E   L I G H T", 18, GOLD))
	var line: ColorRect = ColorRect.new()
	line.color = Color(0.73, 0.62, 0.44, 0.55)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(line)
	var space: Control = Control.new()
	space.custom_minimum_size.y = 11.0
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(space)

	var has_checkpoint: bool = not SaveManager.get_checkpoint(GameManager.JOURNEY_ID).is_empty()
	var has_embers: bool = not SaveManager.get_collectibles(GameManager.JOURNEY_ID).is_empty()
	var has_progress: bool = has_checkpoint or has_embers
	var finished: bool = SaveManager.is_level_completed(GameManager.JOURNEY_ID)
	if has_progress and not finished:
		_add_action(content, "Continue", _open_journey.bind(true))
	if has_progress or finished:
		_add_action(content, "New Journey", _show_page.bind(Page.RESTART))
	else:
		_add_action(content, "Begin Journey", _open_journey.bind(false))
	_add_action(content, "Settings", _show_page.bind(Page.SETTINGS))
	if not GameManager.journey_error.is_empty():
		content.add_child(_make_label(GameManager.journey_error, 20, GOLD))
	if GameManager.has_mobile_profile():
		var report_button: Button = _make_button("Copy Startup Report", _copy_startup_report)
		content.add_child(report_button)


func _copy_startup_report() -> void:
	DisplayServer.clipboard_set(GameManager.get_startup_report())
	var button: Button = _root.find_child("CopyStartupReport", true, false) as Button
	if button != null:
		button.text = "Report Copied"


func _open_journey(continue_saved: bool) -> void:
	GameManager.open_journey(continue_saved)


func _build_dialog(next_page: Page) -> void:
	var center: CenterContainer = CenterContainer.new()
	_safe_content.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = 620.0 if next_page == Page.SETTINGS else 392.0
	center.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 14)
	panel.add_child(content)
	match next_page:
		Page.PAUSE:
			content.add_child(_make_label("Paused", 44, INK, TITLE_FONT))
			_add_action(content, "Resume", resume_game)
			_add_action(content, "Retry Checkpoint", _retry_checkpoint)
			_add_action(content, "Settings", _show_page.bind(Page.SETTINGS))
			_add_action(content, "Return to Title", GameManager.open_title)
		Page.SETTINGS:
			content.add_child(_make_label("Settings", 44, INK, TITLE_FONT))
			_settings_scroll = ScrollContainer.new()
			_settings_scroll.name = "SettingsScroll"
			_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			_settings_scroll.follow_focus = true
			content.add_child(_settings_scroll)
			_build_settings(_settings_scroll)
			_add_action(content, "Back", _show_page.bind(Page.HOME if title_screen else Page.PAUSE))
		Page.RESTART:
			content.add_child(_make_label("New Journey", 42, INK, TITLE_FONT))
			content.add_child(_make_label("Replace your saved journey?", 22, GOLD))
			_add_action(content, "Back", _show_page.bind(Page.HOME))
			_add_action(content, "Start Over", _restart_journey)
		Page.COMPLETE:
			content.add_child(_make_label("Beacon Restored", 44, INK, TITLE_FONT))
			content.add_child(_make_label("Embers recovered   %d / %d" % [_ember_count, _ember_total], 22, GOLD))
			_add_action(content, "Return to Title", GameManager.open_title)


func _build_settings(content: ScrollContainer) -> void:
	var grid: GridContainer = GridContainer.new()
	_settings_grid = grid
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.minimum_size_changed.connect(_layout_safe_area)
	grid.add_theme_constant_override(&"h_separation", 28)
	grid.add_theme_constant_override(&"v_separation", 7)
	content.add_child(grid)

	_add_setting(grid, "Graphics", _make_options(["Low", "Medium", "High"], int(GameManager.quality_preset),
		func(index: int) -> void: GameManager.set_quality_preset(index as GameManager.QualityPreset)))
	var frame_rate: OptionButton = _make_options(["30 FPS", "60 FPS"], int(Engine.max_fps != 30),
		func(index: int) -> void: SaveManager.set_setting("target_fps", 30 if index == 0 else 60))
	frame_rate.disabled = GameManager.recovery_active
	_add_setting(grid, "Frame Rate", frame_rate)
	for bus: String in ["master", "music", "ambience", "sfx"]:
		var slider: HSlider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = SaveManager.get_volume(bus)
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		slider.drag_ended.connect(_on_slider_released)
		slider.focus_exited.connect(_save_slider_values)
		var label: String = "Effects" if bus == "sfx" else bus.capitalize()
		_add_setting(grid, label, slider)
	_add_setting(grid, "Camera Shake", _make_toggle("camera_shake"))
	_add_setting(grid, "Vibration", _make_toggle("vibration"))
	if title_screen and GameManager.has_mobile_profile():
		_add_setting(grid, "Enhanced Mobile Effects", _make_toggle("enhanced_mobile_effects"))
		var recovery: CheckButton = CheckButton.new()
		recovery.button_pressed = GameManager.should_use_recovery()
		recovery.toggled.connect(func(enabled: bool) -> void: SaveManager.set_setting("startup_recovery", enabled))
		_add_setting(grid, "Startup Recovery", recovery)


func _add_setting(grid: GridContainer, caption: String, field: Control) -> void:
	var label: Label = _make_label(caption, 22, INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	field.name = caption.replace(" ", "")
	field.custom_minimum_size = Vector2(236.0, 42.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	if _primary == null and field is Button:
		_primary = field as Button


func _make_options(options: Array[String], selected: int, callback: Callable) -> OptionButton:
	var option: OptionButton = OptionButton.new()
	for value: String in options:
		option.add_item(value)
	option.select(selected)
	option.item_selected.connect(callback)
	return option


func _make_toggle(key: String) -> CheckButton:
	var check: CheckButton = CheckButton.new()
	check.button_pressed = bool(SaveManager.get_setting(key))
	check.toggled.connect(func(enabled: bool) -> void: SaveManager.set_setting(key, enabled))
	return check


func _on_volume_changed(value: float, bus: String) -> void:
	SaveManager.set_volume(bus, value, false)


func _on_slider_released(changed: bool) -> void:
	if changed:
		_save_slider_values()


func _save_slider_values() -> void:
	SaveManager.save_data()


func _restart_journey() -> void:
	GameManager.open_journey(false, true)


func _remove_page() -> void:
	if is_instance_valid(_root):
		if page == Page.SETTINGS:
			_save_slider_values()
		remove_child(_root)
		_root.queue_free()
		_root = null
		_safe_content = null
		_home_margin = null
		_settings_scroll = null
		_settings_grid = null


func _on_state_changed(state: GameManager.GameState) -> void:
	_pause_button.visible = state == GameManager.GameState.PLAYING


func _add_action(parent: VBoxContainer, caption: String, callback: Callable) -> void:
	var button: Button = _make_button(caption, callback)
	parent.add_child(button)
	if _primary == null:
		_primary = button


func _make_button(caption: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.name = caption.replace(" ", "").validate_node_name()
	button.text = caption
	button.custom_minimum_size.y = 54.0
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# A touch sends both an emulated mouse event and a screen event.
	# Keep the current controls alive until both have finished dispatching.
	button.pressed.connect(callback, CONNECT_DEFERRED)
	return button


func _make_label(caption: String, size: int, color: Color, font: Font = null) -> Label:
	var label: Label = Label.new()
	label.text = caption
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	if font != null:
		label.add_theme_font_override(&"font", font)
	return label


func _make_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 22
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton"]:
		theme.set_color(&"font_color", type, INK)
		theme.set_color(&"font_hover_color", type, Color.WHITE)
		theme.set_color(&"font_pressed_color", type, GOLD)
		theme.set_stylebox(&"normal", type, _frame(Color("#172528"), Color("#4b5a55"), 14))
		theme.set_stylebox(&"hover", type, _frame(Color("#253535"), GOLD, 14))
		theme.set_stylebox(&"pressed", type, _frame(Color("#253734"), GOLD, 14))
		theme.set_stylebox(&"focus", type, _frame(Color.TRANSPARENT, GOLD, 14))
	theme.set_stylebox(&"panel", &"PanelContainer", _frame(Color("#101d20"), Color("#5c6456"), 26))
	theme.set_stylebox(&"panel", &"PopupMenu", _frame(Color("#172528"), Color("#4b5a55"), 10))
	return theme


func _frame(fill: Color, border: Color, padding: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = float(padding)
	style.content_margin_right = float(padding)
	style.content_margin_top = float(padding) * 0.55
	style.content_margin_bottom = float(padding) * 0.55
	return style
