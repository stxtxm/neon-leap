extends CanvasLayer
## Interface minimaliste « crayon pastel » : papier crème, traits doux,
## une information à la fois. Menu, HUD de course, pause et fin de run.

signal play_pressed
signal retry_pressed
signal menu_pressed
signal pause_pressed
signal resume_pressed
signal mute_pressed
signal update_pressed

const Palette = preload("res://scripts/palette.gd")
const BOLD = preload("res://fonts/Rajdhani-Bold.ttf")
const SEMI = preload("res://fonts/Rajdhani-SemiBold.ttf")
const MEDIUM = preload("res://fonts/Rajdhani-Medium.ttf")
const VIGNETTE_SHADER = preload("res://shaders/vignette.gdshader")
const SPEED_SHADER = preload("res://shaders/speed_lines.gdshader")

var root: Control
var hud_root: Control
var title_root: Control
var pause_root: Control
var over_root: Control
var over_panel: PanelContainer

var score_value: Label
var distance_value: Label
var best_value: Label
var coin_value: Label
var combo_value: Label
var hint_label: Label
var announce_label: Label
var rush_bar: ProgressBar
var rush_state: Label
var rush_fill: StyleBoxFlat
var title_best_value: Label
var over_score: Label
var over_best: Label
var over_record: Label
var over_distance: Label
var over_coins: Label
var over_combo: Label
var mute_buttons: Array[Button] = []
var update_root: VBoxContainer
var update_status: Label
var update_bar: ProgressBar
var update_button: Button

var vignette_material: ShaderMaterial
var speed_material: ShaderMaterial
var flash_rect: ColorRect
var _flash_tween: Tween
var _announce_tween: Tween
var _hint_tween: Tween
var _score_target := 0
var _score_display := 0.0
var _rush_active := false
var _elapsed := 0.0


func _ready() -> void:
	layer = 20
	_build_root()
	_build_effects()
	_build_hud()
	_build_title()
	_build_pause()
	_build_game_over()
	set_muted(false)


func _process(delta: float) -> void:
	_elapsed += delta
	_score_display = lerpf(_score_display, float(_score_target), minf(1.0, delta * 11.0))
	if absf(_score_display - float(_score_target)) < 0.6:
		_score_display = float(_score_target)
	if score_value != null:
		score_value.text = _format_number(int(round(_score_display)))
	if rush_bar != null:
		rush_bar.modulate = Color(1, 1, 1, 0.75 + 0.25 * sin(_elapsed * 8.0)) if _rush_active else Color.WHITE


func _build_root() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var theme_ui := Theme.new()
	theme_ui.default_font = MEDIUM
	theme_ui.default_font_size = 22
	root.theme = theme_ui


func _build_effects() -> void:
	var vignette := ColorRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_material = ShaderMaterial.new()
	vignette_material.shader = VIGNETTE_SHADER
	vignette.material = vignette_material
	root.add_child(vignette)

	var speed := ColorRect.new()
	speed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_material = ShaderMaterial.new()
	speed_material.shader = SPEED_SHADER
	speed_material.set_shader_parameter("tint", Palette.CYAN)
	speed.material = speed_material
	root.add_child(speed)

	flash_rect = ColorRect.new()
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Palette.CYAN
	flash_rect.modulate.a = 0.0
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)


func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_root)

	# Score en haut à gauche, sobre et grand.
	var score_box := VBoxContainer.new()
	score_box.position = Vector2(26, 22)
	score_box.add_theme_constant_override("separation", -4)
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(score_box)

	var caption := _label("SCORE", 15, Palette.MUTED, MEDIUM)
	caption.add_theme_constant_override("outline_size", 4)
	caption.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	score_box.add_child(caption)

	score_value = _label("0", 62, Palette.INK, BOLD)
	score_value.add_theme_constant_override("outline_size", 8)
	score_value.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.95))
	score_box.add_child(score_value)

	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 10)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_box.add_child(meta)
	distance_value = _label("0 m", 20, Palette.MUTED, SEMI)
	meta.add_child(distance_value)
	best_value = _label("BEST 0", 16, Palette.DIM, SEMI)
	meta.add_child(best_value)

	# Pause : petite pastille en haut à droite.
	var pause_button := Button.new()
	pause_button.text = "II"
	pause_button.custom_minimum_size = Vector2(52, 52)
	pause_button.focus_mode = Control.FOCUS_NONE
	_style_button(pause_button, false, 20)
	pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	hud_root.add_child(pause_button)
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -78
	pause_button.offset_right = -26
	pause_button.offset_top = 24
	pause_button.offset_bottom = 76

	# Coquillages + combo, discrètement sous la pastille pause.
	var coin_box := HBoxContainer.new()
	coin_box.add_theme_constant_override("separation", 7)
	coin_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(coin_box)
	coin_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	coin_box.offset_left = -170
	coin_box.offset_right = -26
	coin_box.offset_top = 86
	coin_box.offset_bottom = 122
	coin_box.alignment = BoxContainer.ALIGNMENT_END

	var shell := Polygon2D.new()
	shell.polygon = PackedVector2Array([
		Vector2(9, 0), Vector2(12, 5), Vector2(17, 7), Vector2(15, 13),
		Vector2(9, 18), Vector2(3, 13), Vector2(1, 7), Vector2(6, 5),
	])
	shell.color = Palette.GOLD
	coin_box.add_child(shell)
	coin_value = _label("0", 26, Palette.INK, BOLD)
	coin_value.add_theme_constant_override("outline_size", 5)
	coin_value.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	coin_box.add_child(coin_value)

	combo_value = _label("×2", 24, Palette.MAGENTA, BOLD)
	combo_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_value.add_theme_constant_override("outline_size", 5)
	combo_value.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	combo_value.visible = false
	hud_root.add_child(combo_value)
	combo_value.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	combo_value.offset_left = -120
	combo_value.offset_right = -26
	combo_value.offset_top = 118
	combo_value.offset_bottom = 150

	hint_label = _label("TAP = SAUT · GLISSÉ = GRIND · MAINTENIR = PUMP", 17, Palette.MUTED, SEMI)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_constant_override("outline_size", 5)
	hint_label.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	hud_root.add_child(hint_label)
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_left = 24
	hint_label.offset_right = -24
	hint_label.offset_top = -150
	hint_label.offset_bottom = -120

	# Jauge de flow : fine, pastel, en bas au centre.
	var rush_box := VBoxContainer.new()
	rush_box.add_theme_constant_override("separation", 3)
	rush_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(rush_box)
	rush_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rush_box.offset_left = 180
	rush_box.offset_right = -180
	rush_box.offset_top = -112
	rush_box.offset_bottom = -72

	var rush_head := HBoxContainer.new()
	rush_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rush_box.add_child(rush_head)
	var rush_title := _label("FLOW", 14, Palette.MUTED, BOLD)
	rush_head.add_child(rush_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rush_head.add_child(spacer)
	rush_state = _label("", 14, Palette.CYAN, SEMI)
	rush_head.add_child(rush_state)

	rush_bar = ProgressBar.new()
	rush_bar.min_value = 0
	rush_bar.max_value = 100
	rush_bar.value = 0
	rush_bar.show_percentage = false
	rush_bar.custom_minimum_size = Vector2(0, 10)
	rush_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.75)
	bg.border_color = Color(Palette.SKETCH.r, Palette.SKETCH.g, Palette.SKETCH.b, 0.5)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(6)
	rush_fill = StyleBoxFlat.new()
	rush_fill.bg_color = Palette.CYAN
	rush_fill.set_corner_radius_all(6)
	rush_bar.add_theme_stylebox_override("background", bg)
	rush_bar.add_theme_stylebox_override("fill", rush_fill)
	rush_box.add_child(rush_bar)

	var announce_holder := CenterContainer.new()
	announce_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	announce_holder.offset_top = -130
	announce_holder.offset_bottom = -130
	announce_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(announce_holder)
	announce_label = _label("", 54, Palette.INK, BOLD)
	announce_label.custom_minimum_size = Vector2(680, 90)
	announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	announce_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	announce_label.add_theme_constant_override("outline_size", 12)
	announce_label.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.95))
	announce_label.modulate.a = 0.0
	announce_label.pivot_offset = Vector2(340, 45)
	announce_holder.add_child(announce_label)


func _build_title() -> void:
	title_root = Control.new()
	title_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(title_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.98, 0.93, 0.85, 0.18)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = -20
	center.offset_bottom = -20
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(center)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(640, 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	center.add_child(column)

	var eyebrow := _label("SHOREBREAK", 44, Palette.CYAN, BOLD, 14)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_constant_override("outline_size", 6)
	eyebrow.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	column.add_child(eyebrow)

	var brand_label := _label("SURFERS", 140, Palette.INK, BOLD)
	brand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand_label.add_theme_constant_override("outline_size", 10)
	brand_label.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	column.add_child(brand_label)

	var tagline := _label("une vague · un surfeur · l'infini", 22, Palette.MUTED, SEMI)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(tagline)

	var title_gap := Control.new()
	title_gap.custom_minimum_size = Vector2(0, 14)
	title_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title_gap)

	var best_caption := _label("MEILLEUR SCORE", 14, Palette.DIM, SEMI, 4)
	best_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(best_caption)
	title_best_value = _label("0", 36, Palette.INK, BOLD)
	title_best_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_best_value)

	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 24)
	gap3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap3)

	var play := _button("JOUER", 32, Vector2(400, 84), true)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func() -> void: play_pressed.emit())
	column.add_child(play)

	var gap4 := Control.new()
	gap4.custom_minimum_size = Vector2(0, 16)
	gap4.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap4)

	var hint1 := _label("TAP = SAUT · GLISSÉ = GRIND · MAINTENIR = PUMP · ↕↔ = FIGURES", 16, Palette.MUTED, SEMI)
	hint1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint1)

	var footer := HBoxContainer.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = 24
	footer.offset_right = -24
	footer.offset_top = -60
	footer.offset_bottom = -18
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(footer)

	var mute := _button("SON : ON", 16, Vector2(140, 44), false)
	mute.pressed.connect(func() -> void: mute_pressed.emit())
	mute_buttons.append(mute)
	footer.add_child(mute)

	var version_text := str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	var version := _label("v%s" % version_text, 13, Palette.DIM, MEDIUM)
	version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(version)

	update_root = VBoxContainer.new()
	update_root.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	update_root.offset_left = 150
	update_root.offset_right = -150
	update_root.offset_top = -190
	update_root.offset_bottom = -80
	update_root.add_theme_constant_override("separation", 6)
	update_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	update_root.visible = false
	title_root.add_child(update_root)

	update_status = _label("MISE À JOUR DISPONIBLE", 13, Palette.CYAN, SEMI, 4)
	update_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	update_root.add_child(update_status)

	update_button = _button("INSTALLER", 20, Vector2(0, 52), true)
	update_button.pressed.connect(func() -> void: update_pressed.emit())
	update_root.add_child(update_button)

	update_bar = ProgressBar.new()
	update_bar.min_value = 0
	update_bar.max_value = 100
	update_bar.show_percentage = false
	update_bar.custom_minimum_size = Vector2(0, 8)
	update_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	update_bar.visible = false
	var update_bg := StyleBoxFlat.new()
	update_bg.bg_color = Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.8)
	update_bg.border_color = Color(Palette.SKETCH.r, Palette.SKETCH.g, Palette.SKETCH.b, 0.5)
	update_bg.set_border_width_all(1)
	update_bg.set_corner_radius_all(4)
	var update_fill := StyleBoxFlat.new()
	update_fill.bg_color = Palette.CYAN
	update_fill.set_corner_radius_all(4)
	update_bar.add_theme_stylebox_override("background", update_bg)
	update_bar.add_theme_stylebox_override("fill", update_fill)
	update_root.add_child(update_bar)


func _build_pause() -> void:
	pause_root = Control.new()
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.visible = false
	pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(pause_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.95, 0.9, 0.82, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := _label("PAUSE", 38, Palette.INK, BOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	box.add_child(title)

	var resume := _button("REPRENDRE", 24, Vector2(0, 64), true)
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	box.add_child(resume)

	var menu := _button("MENU", 20, Vector2(0, 54), false)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	box.add_child(menu)

	var mute := _button("SON : ON", 16, Vector2(0, 48), false)
	mute.pressed.connect(func() -> void: mute_pressed.emit())
	mute_buttons.append(mute)
	box.add_child(mute)


func _build_game_over() -> void:
	over_root = Control.new()
	over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over_root.visible = false
	over_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(over_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.95, 0.9, 0.82, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_root.add_child(center)

	over_panel = PanelContainer.new()
	over_panel.custom_minimum_size = Vector2(560, 0)
	over_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(over_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	over_panel.add_child(box)

	var eyebrow := _label("FIN DE RUN", 15, Palette.ORANGE, BOLD, 6)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(eyebrow)

	over_score = _label("0", 76, Palette.INK, BOLD)
	over_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_score.add_theme_constant_override("outline_size", 10)
	over_score.add_theme_color_override("font_outline_color", Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.9))
	box.add_child(over_score)

	over_record = _label("NOUVEAU RECORD !", 19, Palette.GOLD, BOLD, 3)
	over_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_record.visible = false
	box.add_child(over_record)

	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 30)
	box.add_child(stats)
	var distance_col := _stat(stats, "MÈTRES")
	over_distance = distance_col
	var coins_col := _stat(stats, "COQUILLAGES")
	over_coins = coins_col
	var combo_col := _stat(stats, "COMBO MAX")
	over_combo = combo_col

	var best_line := _label("MEILLEUR 0", 16, Palette.MUTED, SEMI)
	best_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_best = best_line
	box.add_child(best_line)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	var retry := _button("REJOUER", 28, Vector2(0, 70), true)
	retry.pressed.connect(func() -> void: retry_pressed.emit())
	box.add_child(retry)

	var menu := _button("MENU", 19, Vector2(0, 52), false)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	box.add_child(menu)


func _stat(parent: HBoxContainer, caption: String) -> Label:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)
	var label := _label(caption, 12, Palette.DIM, SEMI, 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	var value := _label("0", 26, Palette.INK, BOLD)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(value)
	return value


# ---------------------------------------------------------------- API


func set_score(value: int) -> void:
	_score_target = value


func set_distance(meters: float) -> void:
	if distance_value != null:
		distance_value.text = "%d m" % int(meters)


func set_best(value: int) -> void:
	if best_value != null:
		best_value.text = "BEST " + _format_number(value)
	if title_best_value != null:
		title_best_value.text = _format_number(value)


func set_coins(value: int) -> void:
	if coin_value != null:
		coin_value.text = str(value)


func set_combo(value: int) -> void:
	if combo_value == null:
		return
	var shown := value > 1
	combo_value.visible = shown
	if shown:
		combo_value.text = "×%d" % value
		combo_value.add_theme_color_override("font_color",
			Palette.GOLD if value >= 5 else Palette.MAGENTA)


func set_rush(value: float, active: bool) -> void:
	if rush_bar == null:
		return
	_rush_active = active
	rush_bar.value = 100.0 if active else clampf(value, 0.0, 100.0)
	if active:
		rush_fill.bg_color = Palette.GOLD
		rush_state.text = "MAX"
		rush_state.add_theme_color_override("font_color", Palette.GOLD)
	elif value >= 99.5:
		rush_fill.bg_color = Palette.CYAN
		rush_state.text = "PRÊT"
		rush_state.add_theme_color_override("font_color", Palette.CYAN)
	else:
		rush_fill.bg_color = Palette.CYAN
		rush_state.text = ""
		rush_state.add_theme_color_override("font_color", Palette.CYAN)


func set_speed_fx(intensity: float) -> void:
	if speed_material != null:
		speed_material.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))


func set_accent(color: Color) -> void:
	if speed_material != null:
		speed_material.set_shader_parameter("tint", color)


func announce(text: String, color: Color = Palette.INK) -> void:
	if announce_label == null:
		return
	if _announce_tween != null and _announce_tween.is_valid():
		_announce_tween.kill()
	announce_label.text = text
	announce_label.add_theme_color_override("font_color", color)
	announce_label.modulate.a = 0.0
	announce_label.scale = Vector2(0.82, 0.82)
	_announce_tween = create_tween()
	_announce_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_announce_tween.tween_property(announce_label, "modulate:a", 1.0, 0.14)
	_announce_tween.parallel().tween_property(announce_label, "scale", Vector2.ONE, 0.28)
	_announce_tween.tween_interval(0.9)
	_announce_tween.tween_property(announce_label, "modulate:a", 0.0, 0.35)


func flash(color: Color, strength: float = 0.4, duration: float = 0.45) -> void:
	if flash_rect == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_rect.color = color
	flash_rect.modulate.a = strength
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_rect, "modulate:a", 0.0, duration)


func set_hint(text: String, hold: float = 5.0) -> void:
	if hint_label == null:
		return
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	hint_label.text = text
	hint_label.modulate.a = 1.0
	if hold > 0.0:
		_hint_tween = create_tween()
		_hint_tween.tween_interval(hold)
		_hint_tween.tween_property(hint_label, "modulate:a", 0.0, 0.6)


func show_title(best_score: int) -> void:
	title_root.visible = true
	hud_root.visible = false
	pause_root.visible = false
	over_root.visible = false
	set_best(best_score)
	set_speed_fx(0.0)
	if _announce_tween != null and _announce_tween.is_valid():
		_announce_tween.kill()
	announce_label.modulate.a = 0.0


func show_hud() -> void:
	title_root.visible = false
	over_root.visible = false
	pause_root.visible = false
	hud_root.visible = true
	hint_label.modulate.a = 1.0


func show_pause() -> void:
	pause_root.visible = true


func hide_pause() -> void:
	pause_root.visible = false


func show_game_over(stats: Dictionary, is_record: bool) -> void:
	over_root.visible = true
	hud_root.visible = false
	over_score.text = _format_number(int(stats.get("score", 0)))
	over_best.text = "MEILLEUR " + _format_number(int(stats.get("best", 0)))
	over_distance.text = "%d" % int(float(stats.get("distance", 0.0)))
	over_coins.text = str(int(stats.get("coins", 0)))
	over_combo.text = "×%d" % int(stats.get("combo", 0))
	over_record.visible = is_record
	over_panel.modulate.a = 0.0
	over_panel.scale = Vector2(0.92, 0.92)
	over_panel.pivot_offset = over_panel.custom_minimum_size * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(over_panel, "modulate:a", 1.0, 0.18)
	tween.parallel().tween_property(over_panel, "scale", Vector2.ONE, 0.32)


func set_muted(muted: bool) -> void:
	for button in mute_buttons:
		if is_instance_valid(button):
			button.text = "SON : OFF" if muted else "SON : ON"
			button.add_theme_color_override("font_color",
				Palette.DIM if muted else Palette.INK)


func show_update(version: String) -> void:
	if update_root == null:
		return
	update_root.visible = true
	update_bar.visible = false
	update_button.disabled = false
	update_button.text = "INSTALLER v%s" % version
	set_update_message("MISE À JOUR DISPONIBLE", Palette.CYAN)


func hide_update() -> void:
	if update_root != null:
		update_root.visible = false


func set_update_downloading() -> void:
	if update_root == null:
		return
	update_root.visible = true
	update_bar.visible = true
	update_bar.value = 0.0
	update_button.disabled = true
	update_button.text = "TÉLÉCHARGEMENT…"
	set_update_message("TÉLÉCHARGEMENT 0 %", Palette.CYAN)


func set_update_progress(ratio: float) -> void:
	if update_bar == null:
		return
	var percent := int(round(clampf(ratio, 0.0, 1.0) * 100.0))
	update_bar.value = percent
	set_update_message("TÉLÉCHARGEMENT %d %%" % percent, Palette.CYAN)


func set_update_ready(message := "PRÊT À INSTALLER", color: Color = Palette.CYAN) -> void:
	if update_root == null:
		return
	update_root.visible = true
	update_bar.visible = false
	update_button.disabled = false
	update_button.text = "INSTALLER"
	set_update_message(message, color)


func set_update_installing() -> void:
	if update_root == null:
		return
	update_root.visible = true
	update_bar.visible = false
	update_button.disabled = true
	update_button.text = "INSTALLATION…"
	set_update_message("CONFIRMEZ DANS ANDROID", Palette.GOLD)


func set_update_message(text: String, color: Color = Palette.CYAN) -> void:
	if update_status == null:
		return
	update_status.text = text
	update_status.add_theme_color_override("font_color", color)


# ---------------------------------------------------------------- fabriques


func _label(text: String, size: int, color: Color, font: Font,
		tracking: int = 0) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if tracking != 0:
		var variation := FontVariation.new()
		variation.base_font = font
		variation.spacing_glyph = tracking
		label.add_theme_font_override("font", variation)
	else:
		label.add_theme_font_override("font", font)
	return label


func _button(text: String, size: int, min_size: Vector2, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", BOLD)
	button.add_theme_font_size_override("font_size", size)
	_style_button(button, primary, size)
	return button


func _style_button(button: Button, primary: bool, _size: int) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#f2a58c") if primary else Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.92)
	normal.border_color = Color(Palette.SKETCH.r, Palette.SKETCH.g, Palette.SKETCH.b, 0.85)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(18)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	normal.content_margin_top = 12
	normal.content_margin_bottom = 12
	if primary:
		normal.shadow_color = Color(0.55, 0.3, 0.2, 0.25)
		normal.shadow_size = 8

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#f7bda6") if primary else Color("#fffdf6")

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#e8906a") if primary else Color("#f4e8d2")

	var focus := StyleBoxEmpty.new()

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_color", Palette.INK)
	button.add_theme_color_override("font_hover_color", Palette.INK)
	button.add_theme_color_override("font_pressed_color", Palette.INK)
	button.add_theme_color_override("font_focus_color", Palette.INK)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.PAPER.r, Palette.PAPER.g, Palette.PAPER.b, 0.97)
	style.border_color = Color(Palette.SKETCH.r, Palette.SKETCH.g, Palette.SKETCH.b, 0.55)
	style.set_border_width_all(3)
	style.set_corner_radius_all(24)
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	style.shadow_color = Color(0.4, 0.3, 0.2, 0.18)
	style.shadow_size = 18
	return style


func _format_number(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = " " + out
	return out
