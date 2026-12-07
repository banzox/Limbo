class_name JourneyMenu
extends CanvasLayer

enum Page { HOME, CHAPTERS, PAUSE, SETTINGS, RESTART, COMPLETE }

const TITLE_FONT: Font = preload("res://assets/fonts/DejaVuSerif.ttf")
const LANDSCAPE: Texture2D = preload("res://assets/campaigns/containment_bg.png")
const INK: Color = Color("#e1dfd1")
const GOLD: Color = Color("#d7bc85")

const TEXTS: Dictionary = {
	"en": {
		"title": "UMBRA",
		"subtitle": "T O W A R D   T H E   L I G H T",
		"continue": "Continue",
		"new_journey": "New Journey",
		"begin_journey": "Begin Journey",
		"chapters": "Chapters",
		"settings": "Settings",
		"copy_report": "Copy Startup Report",
		"report_copied": "Report Copied",
		"paused": "Paused",
		"resume": "Resume",
		"retry_cp": "Retry Checkpoint",
		"edit_touch": "Edit Touch Layout",
		"done_touch": "Finish Touch Layout",
		"return_title": "Return to Title",
		"back": "Back",
		"replace_save": "Replace your saved journey?",
		"start_over": "Start Over",
		"beacon_restored": "Beacon Restored",
		"embers_fmt": "Embers recovered   %d / %d",
		"ch_title": "Chapters",
		"ch1": "Chapter 1: Containment Sector",
		"ch2": "Chapter 2: Iron Sanctuary",
		"ch3": "Chapter 3: The Abyssal Hive",
		"next_chapter": "Next Chapter",
		"graphics": "Graphics",
		"low": "Low",
		"medium": "Medium",
		"high": "High",
		"frame_rate": "Frame Rate",
		"fps_30": "30 FPS",
		"fps_60": "60 FPS",
		"master": "Master",
		"music": "Music",
		"ambience": "Ambience",
		"effects": "Effects",
		"camera_shake": "Camera Shake",
		"vibration": "Vibration",
		"language": "Language",
		"touch_controls": "Touch Controls",
		"touch_auto": "Auto",
		"touch_on": "On",
		"touch_off": "Off",
		"touch_scale": "Touch Size",
		"touch_opacity": "Touch Opacity",
		"reset_touch": "Reset Touch",
		"reset_btn": "Reset",
		"enhanced_mobile": "Enhanced Mobile Effects",
		"startup_recovery": "Startup Recovery",
	},
	"ar": {
		"title": "أومبرا",
		"subtitle": "نَـحْـوَ  الـنُّـور",
		"continue": "متابعة الرحلة",
		"new_journey": "رحلة جديدة",
		"begin_journey": "ابدأ الرحلة",
		"chapters": "الفصول",
		"settings": "الإعدادات",
		"copy_report": "نسخ تقرير البدء",
		"report_copied": "تم النسخ",
		"paused": "إيقاف مؤقت",
		"resume": "استئناف",
		"retry_cp": "إعادة من آخر فانوس",
		"edit_touch": "تعديل أزرار اللمس",
		"done_touch": "إنهاء تعديل اللمس",
		"return_title": "العودة للقائمة",
		"back": "رجوع",
		"replace_save": "هل تريد استبدال الحفظ الحالي؟",
		"start_over": "ابدأ من البداية",
		"beacon_restored": "أُضيئت المنارة",
		"embers_fmt": "الجمر المستعاد   %d / %d",
		"ch_title": "اختيار الفصل",
		"ch1": "الفصل ١: قطاع الاحتواء",
		"ch2": "الفصل ٢: المعبد الحديدي",
		"ch3": "الفصل ٣: العش السحيق",
		"next_chapter": "الفصل التالي",
		"graphics": "جودة الرسوم",
		"low": "منخفضة",
		"medium": "متوسطة",
		"high": "عالية",
		"frame_rate": "معدل الإطارات",
		"fps_30": "30 إطار",
		"fps_60": "60 إطار",
		"master": "الصوت العام",
		"music": "الموسيقى",
		"ambience": "البيئة",
		"effects": "المؤثرات",
		"camera_shake": "اهتزاز الكاميرا",
		"vibration": "الاهتزاز",
		"language": "اللغة",
		"touch_controls": "أزرار اللمس",
		"touch_auto": "تلقائي",
		"touch_on": "مفعّل",
		"touch_off": "موقّف",
		"touch_scale": "حجم اللمس",
		"touch_opacity": "شفافية اللمس",
		"reset_touch": "إعادة موضع اللمس",
		"reset_btn": "إعادة ضبط",
		"enhanced_mobile": "تأثيرات جوال متقدمة",
		"startup_recovery": "وضع الاسترداد",
	},
}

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
var _arabic_font: SystemFont
var _editing_touch: bool = false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_arabic_font = SystemFont.new()
	_arabic_font.font_names = PackedStringArray(["Segoe UI", "Tahoma", "Arial", "DejaVu Sans"])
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
		_pause_button = _make_button("Ⅱ", pause_game, "Pause")
		_pause_button.visible = GameManager.state == GameManager.GameState.PLAYING
		_pause_button.tooltip_text = "Pause"
		_pause_button.custom_minimum_size = Vector2(64.0, 56.0)
		_pause_button.focus_mode = Control.FOCUS_NONE
		_pause_button.theme = _theme
		add_child(_pause_button)
		_pause_button.size = Vector2(64.0, 56.0)
		GameManager.state_changed.connect(_on_state_changed)
		_layout_safe_area()


func _lang() -> String:
	if SaveManager != null:
		return String(SaveManager.get_setting("language", "en"))
	return "en"


func _tr(key: String) -> String:
	var table: Dictionary = TEXTS.get(_lang(), TEXTS["en"]) as Dictionary
	return String(table.get(key, key))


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
	if _editing_touch:
		_finish_touch_edit()
		return true
	if page == Page.SETTINGS or page == Page.RESTART or page == Page.CHAPTERS:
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
	if _editing_touch:
		_finish_touch_edit()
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
	content.add_theme_constant_override(&"separation", 10)
	content.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_home_margin.add_child(content)

	var heading_font: Font = _arabic_font if _lang() == "ar" else TITLE_FONT
	content.add_child(_make_label(_tr("title"), 82 if _lang() == "ar" else 90, INK, heading_font))
	content.add_child(_make_label(_tr("subtitle"), 18, GOLD, _arabic_font if _lang() == "ar" else null))
	var line: ColorRect = ColorRect.new()
	line.color = Color(0.73, 0.62, 0.44, 0.55)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(line)
	var space: Control = Control.new()
	space.custom_minimum_size.y = 6.0
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(space)

	var has_checkpoint: bool = not SaveManager.get_checkpoint(GameManager.JOURNEY_ID).is_empty()
	var has_embers: bool = not SaveManager.get_collectibles(GameManager.JOURNEY_ID).is_empty()
	var has_progress: bool = has_checkpoint or has_embers
	var finished: bool = SaveManager.is_level_completed(GameManager.JOURNEY_ID)
	if has_progress and not finished:
		_add_action(content, _tr("continue"), _open_journey.bind(true), "Continue")
	if has_progress or finished:
		_add_action(content, _tr("new_journey"), _show_page.bind(Page.RESTART), "NewJourney")
	else:
		_add_action(content, _tr("begin_journey"), _open_journey.bind(false), "BeginJourney")
	_add_action(content, _tr("chapters"), _show_page.bind(Page.CHAPTERS), "Chapters")
	_add_action(content, _tr("settings"), _show_page.bind(Page.SETTINGS), "Settings")
	if not GameManager.journey_error.is_empty():
		content.add_child(_make_label(GameManager.journey_error, 20, GOLD))
	if GameManager.has_mobile_profile():
		var report_button: Button = _make_button(_tr("copy_report"), _copy_startup_report, "CopyStartupReport")
		content.add_child(report_button)


func _copy_startup_report() -> void:
	DisplayServer.clipboard_set(GameManager.get_startup_report())
	var button: Button = _root.find_child("CopyStartupReport", true, false) as Button
	if button != null:
		button.text = _tr("report_copied")


func _open_journey(continue_saved: bool) -> void:
	GameManager.open_journey(continue_saved)


func _open_chapter(chapter_id: int) -> void:
	var has_saved: bool = not SaveManager.get_checkpoint(chapter_id).is_empty() and not SaveManager.is_level_completed(chapter_id)
	GameManager.open_chapter(chapter_id, has_saved)


func _build_dialog(next_page: Page) -> void:
	var center: CenterContainer = CenterContainer.new()
	_safe_content.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = 620.0 if next_page == Page.SETTINGS else 430.0
	center.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 12)
	panel.add_child(content)
	var heading_font: Font = _arabic_font if _lang() == "ar" else TITLE_FONT
	match next_page:
		Page.CHAPTERS:
			content.add_child(_make_label(_tr("ch_title"), 40, INK, heading_font))
			var c1_done: String = "  ✓" if SaveManager.is_level_completed(1) else ""
			var c2_done: String = "  ✓" if SaveManager.is_level_completed(2) else ""
			var c3_done: String = "  ✓" if SaveManager.is_level_completed(3) else ""
			_add_action(content, _tr("ch1") + c1_done, _open_chapter.bind(1), "Chapter1")
			_add_action(content, _tr("ch2") + c2_done, _open_chapter.bind(2), "Chapter2")
			_add_action(content, _tr("ch3") + c3_done, _open_chapter.bind(3), "Chapter3")
			_add_action(content, _tr("back"), _show_page.bind(Page.HOME), "Back")
		Page.PAUSE:
			content.add_child(_make_label(_tr("paused"), 42, INK, heading_font))
			_add_action(content, _tr("resume"), resume_game, "Resume")
			_add_action(content, _tr("retry_cp"), _retry_checkpoint, "RetryCheckpoint")
			if InputManager.touch_enabled:
				_add_action(content, _tr("edit_touch"), _begin_touch_edit, "EditTouchLayout")
			_add_action(content, _tr("settings"), _show_page.bind(Page.SETTINGS), "Settings")
			_add_action(content, _tr("return_title"), GameManager.open_title, "ReturntoTitle")
		Page.SETTINGS:
			content.add_child(_make_label(_tr("settings"), 42, INK, heading_font))
			_settings_scroll = ScrollContainer.new()
			_settings_scroll.name = "SettingsScroll"
			_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			_settings_scroll.follow_focus = true
			content.add_child(_settings_scroll)
			_build_settings(_settings_scroll)
			_add_action(content, _tr("back"), _show_page.bind(Page.HOME if title_screen else Page.PAUSE), "Back")
		Page.RESTART:
			content.add_child(_make_label(_tr("new_journey"), 40, INK, heading_font))
			content.add_child(_make_label(_tr("replace_save"), 22, GOLD))
			_add_action(content, _tr("back"), _show_page.bind(Page.HOME), "Back")
			_add_action(content, _tr("start_over"), _restart_journey, "StartOver")
		Page.COMPLETE:
			content.add_child(_make_label(_tr("beacon_restored"), 42, INK, heading_font))
			content.add_child(_make_label(_tr("embers_fmt") % [_ember_count, _ember_total], 22, GOLD))
			if GameManager.active_chapter_id < GameManager.get_chapter_count():
				_add_action(content, _tr("next_chapter"), _open_chapter.bind(GameManager.active_chapter_id + 1), "NextChapter")
			_add_action(content, _tr("return_title"), GameManager.open_title, "ReturntoTitle")


func _begin_touch_edit() -> void:
	_editing_touch = true
	_remove_page()
	InputManager.set_touch_enabled(true)
	InputManager.set_touch_edit_mode(true)
	var controls: CanvasLayer = InputManager.touch_controls
	if controls != null:
		controls.visible = true

	var bar: CenterContainer = CenterContainer.new()
	bar.name = "TouchEditBar"
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_top = 24.0
	add_child(bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	bar.add_child(row)
	var done_btn: Button = _make_button(_tr("done_touch"), _finish_touch_edit, "FinishTouchLayout")
	done_btn.theme = _theme
	row.add_child(done_btn)
	var reset_btn: Button = _make_button(_tr("reset_btn"), _reset_touch_layout, "ResetTouchLayout")
	reset_btn.theme = _theme
	row.add_child(reset_btn)
	_root = bar


func _reset_touch_layout() -> void:
	var controls: CanvasLayer = InputManager.touch_controls
	if controls != null and controls.has_method(&"reset_layout"):
		controls.call(&"reset_layout")


func _finish_touch_edit() -> void:
	if not _editing_touch:
		return
	_editing_touch = false
	InputManager.set_touch_edit_mode(false)
	InputManager.set_input_blocked(true)
	_show_page(Page.PAUSE)


func _build_settings(content: ScrollContainer) -> void:
	var grid: GridContainer = GridContainer.new()
	_settings_grid = grid
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.minimum_size_changed.connect(_layout_safe_area)
	grid.add_theme_constant_override(&"h_separation", 28)
	grid.add_theme_constant_override(&"v_separation", 7)
	content.add_child(grid)

	var lang_idx: int = 1 if _lang() == "ar" else 0
	_add_setting(grid, _tr("language"), _make_options(["English", "العربية"], lang_idx, _on_language_selected), "Language")
	_add_setting(grid, _tr("graphics"), _make_options([_tr("low"), _tr("medium"), _tr("high")], int(GameManager.quality_preset),
		func(index: int) -> void: GameManager.set_quality_preset(index as GameManager.QualityPreset)), "Graphics")
	var frame_rate: OptionButton = _make_options([_tr("fps_30"), _tr("fps_60")], int(Engine.max_fps != 30),
		func(index: int) -> void: SaveManager.set_setting("target_fps", 30 if index == 0 else 60))
	frame_rate.disabled = GameManager.recovery_active
	_add_setting(grid, _tr("frame_rate"), frame_rate, "FrameRate")
	for bus: String in ["master", "music", "ambience", "sfx"]:
		var slider: HSlider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = SaveManager.get_volume(bus)
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		slider.drag_ended.connect(_on_slider_released)
		slider.focus_exited.connect(_save_slider_values)
		var label_key: String = "effects" if bus == "sfx" else bus
		var node_key: String = "Effects" if bus == "sfx" else bus.capitalize()
		_add_setting(grid, _tr(label_key), slider, node_key)
	_add_setting(grid, _tr("camera_shake"), _make_toggle("camera_shake"), "CameraShake")
	_add_setting(grid, _tr("vibration"), _make_toggle("vibration"), "Vibration")

	var touch_pref: int = int(SaveManager.get_setting("touch_controls", -1))
	var touch_idx: int = 0 if touch_pref < 0 else (1 if touch_pref == 1 else 2)
	_add_setting(grid, _tr("touch_controls"), _make_options([_tr("touch_auto"), _tr("touch_on"), _tr("touch_off")], touch_idx,
		func(index: int) -> void: SaveManager.set_setting("touch_controls", -1 if index == 0 else (1 if index == 1 else 0))), "TouchControls")

	var touch_layout: Dictionary = SaveManager.get_touch_layout()
	var scale_slider: HSlider = HSlider.new()
	scale_slider.min_value = 0.7
	scale_slider.max_value = 1.5
	scale_slider.step = 0.05
	scale_slider.value = float(touch_layout.get("scale", 1.0))
	scale_slider.value_changed.connect(func(v: float) -> void: _update_touch_layout_value("scale", v))
	_add_setting(grid, _tr("touch_scale"), scale_slider, "TouchSize")

	var opacity_slider: HSlider = HSlider.new()
	opacity_slider.min_value = 0.15
	opacity_slider.max_value = 0.85
	opacity_slider.step = 0.05
	opacity_slider.value = float(touch_layout.get("opacity", 0.42))
	opacity_slider.value_changed.connect(func(v: float) -> void: _update_touch_layout_value("opacity", v))
	_add_setting(grid, _tr("touch_opacity"), opacity_slider, "TouchOpacity")

	var reset_touch: Button = _make_button(_tr("reset_btn"), _reset_touch_layout, "ResetTouch")
	_add_setting(grid, _tr("reset_touch"), reset_touch, "ResetTouch")

	if title_screen and GameManager.has_mobile_profile():
		_add_setting(grid, _tr("enhanced_mobile"), _make_toggle("enhanced_mobile_effects"), "EnhancedMobileEffects")
		var recovery: CheckButton = CheckButton.new()
		recovery.button_pressed = GameManager.should_use_recovery()
		recovery.toggled.connect(func(enabled: bool) -> void: SaveManager.set_setting("startup_recovery", enabled))
		_add_setting(grid, _tr("startup_recovery"), recovery, "StartupRecovery")


func _on_language_selected(index: int) -> void:
	SaveManager.set_setting("language", "ar" if index == 1 else "en")
	_show_page(Page.SETTINGS)


func _update_touch_layout_value(key: String, val: float) -> void:
	var layout: Dictionary = SaveManager.get_touch_layout()
	layout[key] = val
	SaveManager.set_touch_layout(layout)


func _add_setting(grid: GridContainer, caption: String, field: Control, node_name: String = "") -> void:
	var label: Label = _make_label(caption, 20, INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	field.name = node_name if not node_name.is_empty() else caption.replace(" ", "")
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


func _add_action(parent: VBoxContainer, caption: String, callback: Callable, node_name: String = "") -> void:
	var button: Button = _make_button(caption, callback, node_name)
	parent.add_child(button)
	if _primary == null:
		_primary = button


func _make_button(caption: String, callback: Callable, node_name: String = "") -> Button:
	var button: Button = Button.new()
	button.name = node_name if not node_name.is_empty() else caption.replace(" ", "").validate_node_name()
	button.text = caption
	button.custom_minimum_size.y = 48.0
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
	theme.default_font = _arabic_font
	theme.default_font_size = 21
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton"]:
		theme.set_color(&"font_color", type, INK)
		theme.set_color(&"font_hover_color", type, Color.WHITE)
		theme.set_color(&"font_pressed_color", type, GOLD)
		theme.set_stylebox(&"normal", type, _frame(Color("#172528"), Color("#4b5a55"), 14))
		theme.set_stylebox(&"hover", type, _frame(Color("#253535"), GOLD, 14))
		theme.set_stylebox(&"pressed", type, _frame(Color("#253734"), GOLD, 14))
		theme.set_stylebox(&"focus", type, _frame(Color.TRANSPARENT, GOLD, 14))
	theme.set_stylebox(&"panel", &"PanelContainer", _frame(Color("#101d20"), Color("#5c6456"), 24))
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
	style.content_margin_top = float(padding) * 0.50
	style.content_margin_bottom = float(padding) * 0.50
	return style
