extends Control
## 설정 창 (Esc). hud.gd가 만들어 Root에 붙인다.
## 열려 있는 동안 게임은 멈춘다 (GameState.ui_blocking: 쪽지를 읽을 때와 같은 방식 → 밤 시계도 멈춤).
##  - 소리 크기 / 마우스 감도 / 화면 밝기: 값은 GameState에 두고 user://settings.cfg에 저장된다 (다음에 켜도 남음)
##  - 조작법: 튜토리얼이 끝난 뒤 다시 볼 곳이 없어서 여기 둔다. 키 이름은 입력 맵에서 읽는다 (키를 바꾸면 따라감)
##  - 계속하기 / 처음부터 다시 (F9와 같음)
## 키를 새로 늘리지 않으려고 Esc에 붙였다 (원래 Esc는 마우스를 풀어 주기만 했다).
## 웹에서는 브라우저가 Esc를 먼저 가져가 마우스 잠금만 풀고 게임에는 키를 안 넘겨 주기도 한다 →
## hud.gd가 "마우스 잠금이 풀렸다"를 보고도 이 창을 연다.

signal closed

@export var panel_width := 560.0
@export var volume_range := Vector2(0.0, 1.0)
@export var mouse_range := Vector2(0.3, 2.5)        ## 마우스 감도 배수의 범위
@export var brightness_range := Vector2(0.8, 1.8)   ## 화면 밝기 배수의 범위

## 조작법 표: [키 표시, 설명]. {액션이름}은 입력 맵의 키 이름으로 바뀐다
const CONTROLS := [
	["{move_forward}{move_left}{move_back}{move_right}", "이동"],
	["{sprint}", "달리기 (발소리에 광인이 몰려온다)"],
	["{toggle_lamp} · 우클릭", "헤드램프 켜기·끄기"],
	["마우스 휠", "헤드램프 초점"],
	["{interact}", "상호작용 · 문 (살짝 → 활짝 → 닫힘)"],
	["{interact} 길게", "뒤지기 · 차광막 · 크랭크 · 수술등 배터리"],
	["{lantern}", "랜턴 놓기·줍기"],
	["{throw}", "케미라이트 던지기"],
	["{swing} · 좌클릭", "경광봉 휘두르기"],
	["{shove}", "밀치기 (붙잡혔을 때)"],
	["{check_pocket}", "주머니 확인 · 길게 누르면 붕대 감기"],
	["{restart}", "처음부터 다시"],
]

var sliders := {}   # "volume" / "mouse" / "brightness" → HSlider

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()   # 뒤를 어둡게 덮고, 창 밖을 눌러도 게임으로 클릭이 새지 않게 막는다
	dim.color = Color(0, 0, 0, 0.4)   # 너무 어둡게 덮으면 화면 밝기를 맞출 때 뒤의 게임 화면이 안 보인다
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.075, 0.07, 0.96)
	box.border_color = Color(0.92, 0.9, 0.84, 0.35)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 34.0
	box.content_margin_right = 34.0
	box.content_margin_top = 24.0
	box.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(panel_width, 0)
	holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_label("설정", 24, 1.0))
	v.add_child(_rule())
	_slider(v, "volume", "소리 크기", volume_range, GameState.volume)
	_slider(v, "mouse", "마우스 감도", mouse_range, GameState.mouse_mult)
	_slider(v, "brightness", "화면 밝기", brightness_range, GameState.brightness)
	v.add_child(_rule())
	v.add_child(_label("조작법", 16, 0.7))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 3)
	for row in CONTROLS:
		grid.add_child(_label(_keys(row[0]), 15, 1.0))
		grid.add_child(_label(row[1], 15, 0.75))
	v.add_child(grid)
	v.add_child(_rule())
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	v.add_child(buttons)
	var resume := _button("계속하기 (Esc)")
	resume.pressed.connect(close)
	buttons.add_child(resume)
	var again := _button("처음부터 다시")
	again.pressed.connect(_restart)
	buttons.add_child(again)

func open() -> void:
	if visible:
		return
	for k in sliders:   # 다른 데서 바뀐 값이 있으면 맞춘다
		sliders[k].set_value_no_signal({"volume": GameState.volume, "mouse": GameState.mouse_mult, "brightness": GameState.brightness}[k])
	visible = true
	GameState.ui_blocking = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	if not visible:
		return
	visible = false
	GameState.ui_blocking = false
	GameState.save_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # (웹에서는 브라우저가 거절할 수 있다. 그때는 화면을 한 번 누르면 잡힌다)
	closed.emit()

func _restart() -> void:
	visible = false
	GameState.ui_blocking = false
	GameState.save_settings()
	get_tree().reload_current_scene()

func _changed(value: float, key: String) -> void:
	match key:
		"volume": GameState.volume = value
		"mouse": GameState.mouse_mult = value
		"brightness": GameState.brightness = value
	GameState.apply_settings()   # 밝기·소리는 움직이는 대로 바로 보이고 들린다

# ---------- 만들기 ----------
func _slider(parent: Control, key: String, title: String, r: Vector2, value: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var l := _label(title, 16, 0.9)
	l.custom_minimum_size = Vector2(120, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = r.x
	s.max_value = r.y
	s.step = 0.01
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(260, 24)
	s.value_changed.connect(_changed.bind(key))
	row.add_child(s)
	parent.add_child(row)
	sliders[key] = s

func _label(text: String, size: int, alpha: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.92, 0.9, 0.84, alpha))
	return l

func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.92, 0.9, 0.84, 0.2)
	r.custom_minimum_size = Vector2(0, 1)
	return r

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(170, 38)
	b.focus_mode = Control.FOCUS_NONE   # Space·Enter(밀치기 키)로 엉뚱하게 눌리지 않게
	return b

## {액션이름}을 지금 키 설정의 키 이름으로 (tutorial.gd와 같은 방식)
func _keys(s: String) -> String:
	for a in InputMap.get_actions():
		var token := "{%s}" % a
		if s.contains(token):
			s = s.replace(token, _key_name(a))
	return s

func _key_name(action: StringName) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
	return String(action)
