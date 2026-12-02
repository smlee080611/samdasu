extends CanvasLayer
## 화면 UI. 숫자 대신 몸으로 보여준다.
##  - 굳음: 화면 가장자리가 돌로 변하고(Screen 셰이더) 금이 자란다(Cracks)
##  - 붙잡힘: 가장자리가 붉게 번진다
##  - 배터리: 숫자 없음. 헤드램프 빛이 누레지고 짧아진다(headlamp.gd)
##  - 스태미나: 왼쪽 아래 막대 하나(PEAK식). 굳음·부상이 최대치를 오른쪽 끝부터 깎는다(stamina_bar.gd). 붕대 개수도 옆에
##  - 구출 수·차광막 수: 숫자 없음. 구한 사람은 엘리베이터 홀에 모이고, 목표는 간호사실 현황판에
##  - 메시지: 주인공의 생각과 들리는 말만 아래쪽 자막으로 / 상호작용: 조준점 아래 작은 글씨
##  - 튜토리얼 안내: 같은 자막 한 줄 + 그 위의 작은 키 표시 (tutorial.gd가 GameState.show_tip으로 보냄)
##  - 개발용: F1을 누르는 동안 왼쪽 아래에 배터리·랜턴·구출·차광막 (에디터 실행 때만)
##  - 쪽지 읽기 패널, 시작 연출
## 게임 로직은 모르고 GameState와 플레이어 값을 읽어서 보여주기만 한다.

const INTRO := [
	"새벽 2시 10분.\n병원 전체가 정전됐다.",
	"비상발전기는 돌지 않았다.",
	"불 꺼진 병동에서\n사람들이 하나둘 움직이지 않게 되었다.",
	"나는 야간 근무 간호사다.",
	"손끝이 조금씩 무거워진다.\n어둠 속에 오래 있으면 안 된다.",
	"헤드램프 하나.\n나머지는 현관 앞에 챙겨 둔 것뿐이다.",
]
const GOAL := "사람들을 깨워 이 마당으로 데리고 나와야 한다. 먼저 현관 옆 선반의 보급품부터 챙기자."
const CONTROLS := "WASD 이동 · 마우스 둘러보기 · F/우클릭 헤드램프 · 휠 초점 · 좌클릭/V 휘두르기 · Space 밀치기 · Q 랜턴 · G 케미라이트(C 확인, C 길게 붕대) · E 문(누를 때마다 틈→활짝→닫힘) · E 길게 뒤지기 · Shift 달리기 · F9 다시"

@onready var screen_mat: ShaderMaterial = $Root/Screen.material
@onready var cracks = $Root/Cracks
@onready var hint: Label = $Root/Hint
@onready var subtitle: Label = $Root/Subtitle
@onready var controls: Label = $Root/Controls
@onready var status = $Root/Status
@onready var stamina_bar = $Root/StaminaBar
@onready var center: Label = $Root/Center
@onready var note: Control = $Root/Note
@onready var note_title: Label = $Root/Note/Margin/VBox/Title
@onready var note_body: Label = $Root/Note/Margin/VBox/Body
@onready var intro: ColorRect = $Root/Intro
@onready var intro_text: Label = $Root/Intro/Text

var player: Node
var fader: ColorRect
var subtitle_tw: Tween
var key_box: CenterContainer   # 튜토리얼의 작은 키 표시 (자막 바로 위)
var key_label: Label
var key_tw: Tween
var key_hold := false         # 그 단계를 끝낼 때까지 흐리게 남겨 두는 중
@export var key_hold_alpha := 0.4   ## 자막이 사라진 뒤 흐리게 남는 키 표시의 진하기
var intro_tw: Tween
var stiff_shown := 0.0
var result_t := 0.0

func _ready() -> void:
	# 한글 폰트는 프로젝트에 넣은 파일을 쓴다. 웹(브라우저)에서는 시스템 폰트를 못 써서 SystemFont면 글자가 네모로 나온다
	var f: Font = load("res://fonts/Pretendard-Regular.otf")
	$Root.theme = Theme.new()
	$Root.theme.default_font = f
	$Root.theme.default_font_size = 18
	add_to_group("hud")
	# 층을 옮길 때 잠깐 화면을 덮는 검은 막 (계단을 오르내리는 동안)
	fader = ColorRect.new()
	fader.color = Color.BLACK
	fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fader.modulate.a = 0.0
	$Root.add_child(fader)
	$Root.move_child(fader, $Root/Subtitle.get_index())   # 자막(층에 올라왔을 때의 생각)은 막 위에 보이게
	GameState.message.connect(_on_message)
	_make_key_hint()
	GameState.tip.connect(_show_tip)
	GameState.tip_cleared.connect(_clear_tip)
	GameState.note_opened.connect(_open_note)
	_make_paper()
	# 설정 창 (Esc): 소리 크기, 마우스 감도, 화면 밝기, 조작법. 맨 위에 그려지게 Root의 마지막 자식으로 둔다
	settings = Control.new()
	settings.set_script(load("res://scripts/ui/settings_panel.gd"))
	$Root.add_child(settings)
	GameState.apply_settings.call_deferred()   # 저장해 둔 화면 밝기를 이 판의 환경에 다시 입힌다
	GameState.relay.connect(_play_relay)
	note.visible = false
	subtitle.modulate.a = 0.0
	if GameState.intro_seen:
		intro.visible = false
		controls.modulate.a = 0.0
	else:
		_play_intro()

# ---------- 시작 연출 ----------
func _play_intro() -> void:
	GameState.ui_blocking = true
	intro.visible = true
	intro.modulate.a = 1.0
	intro_text.modulate.a = 0.0
	controls.modulate.a = 0.0
	intro_tw = create_tween()
	for line in INTRO:
		intro_tw.tween_callback(intro_text.set.bind("text", line))
		intro_tw.tween_property(intro_text, "modulate:a", 1.0, 0.9)
		intro_tw.tween_interval(1.6 + line.length() * 0.03)
		intro_tw.tween_property(intro_text, "modulate:a", 0.0, 0.7)
	intro_tw.tween_callback(_end_intro)

func _end_intro() -> void:
	if intro_tw:
		intro_tw.kill()
	GameState.intro_seen = true
	GameState.ui_blocking = false
	var t := create_tween()
	t.tween_property(intro, "modulate:a", 0.0, 1.5)
	t.tween_callback(intro.hide)
	_show_subtitle(GOAL, 6.0)
	if GameState.tutorial_on:
		return   # 첫 판은 튜토리얼이 키를 하나씩 알려 준다. 조작 안내를 한 줄로 한꺼번에 띄우지 않는다
	var c := create_tween()
	c.tween_property(controls, "modulate:a", 0.85, 1.0)
	c.tween_interval(12.0)
	c.tween_property(controls, "modulate:a", 0.0, 2.0)

# ---------- 교대 ----------
func _play_relay(text: String) -> void:
	GameState.ui_blocking = true
	intro.visible = true
	intro.modulate.a = 0.0
	$Root/Intro/Skip.visible = false
	intro_text.text = text
	intro_text.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(intro, "modulate:a", 1.0, 0.6)
	t.tween_property(intro_text, "modulate:a", 1.0, 0.8)
	t.tween_interval(2.6)
	t.tween_callback(Sfx.play.bind("inhale", -4.0, 0.0))
	t.tween_property(intro_text, "modulate:a", 0.0, 0.6)
	t.tween_callback(func(): GameState.ui_blocking = false)
	t.tween_property(intro, "modulate:a", 0.0, 1.2)
	t.tween_callback(intro.hide)

# ---------- 쪽지 ----------
func _open_note(title: String, body: String) -> void:
	note_title.text = title
	note_body.text = body
	note.visible = true
	note.modulate.a = 0.0
	create_tween().tween_property(note, "modulate:a", 1.0, 0.25)
	Sfx.play("curtain", -14.0, 0.3)   # 종이 바스락 대용

func _close_note() -> void:
	note.visible = false
	GameState.ui_blocking = false

func _input(e: InputEvent) -> void:
	var pressed: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)
	if intro.visible and not GameState.intro_seen:
		if pressed:
			_end_intro()
			if e is InputEventMouseButton:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
		return
	if note.visible and pressed:
		if e.is_action_pressed("interact") or e is InputEventMouseButton \
				or (e is InputEventKey and e.physical_keycode == KEY_ESCAPE):
			_close_note()
			get_viewport().set_input_as_handled()
		return
	# Esc: 설정 창 열기·닫기 (결과 화면·게임 끝 화면에서는 열지 않는다)
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		if settings.visible:
			settings.close()
			get_viewport().set_input_as_handled()
		elif _can_open_settings():
			settings.open()
			get_viewport().set_input_as_handled()

func _can_open_settings() -> bool:
	return not settings.visible and not GameState.ui_blocking and not GameState.night_over and not GameState.game_over and not GameState.won

# ---------- 자막 ----------
func _show_subtitle(text: String, seconds := 4.0) -> void:
	subtitle.text = text
	if subtitle_tw:
		subtitle_tw.kill()
	subtitle_tw = create_tween()
	subtitle_tw.tween_property(subtitle, "modulate:a", 1.0, 0.25)
	subtitle_tw.tween_interval(seconds)
	subtitle_tw.tween_property(subtitle, "modulate:a", 0.0, 1.0)

## 주인공의 생각·들리는 말이 새로 뜨면, 밝게 떠 있던 키 표시는 그 자막의 것이 아니니 물러난다
func _on_message(text: String) -> void:
	_show_subtitle(text)
	if key_label.text != "" and key_box.modulate.a > key_hold_alpha:
		_fade_key(key_hold_alpha if key_hold else 0.0, 0.3)

# ---------- 튜토리얼 안내 ----------
## 작은 키 표시: 자막 바로 위, 가는 테두리의 키 모양 하나. 깜빡이거나 움직이지 않는다
func _make_key_hint() -> void:
	key_box = CenterContainer.new()
	key_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	key_box.offset_top = -166.0
	key_box.offset_bottom = -136.0
	key_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_box.modulate.a = 0.0
	key_label = Label.new()
	key_label.add_theme_font_size_override("font_size", 15)
	key_label.add_theme_color_override("font_color", Color(0.92, 0.9, 0.84))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	box.border_color = Color(0.92, 0.9, 0.84, 0.6)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 3.0
	key_label.add_theme_stylebox_override("normal", box)
	key_box.add_child(key_label)
	$Root.add_child(key_box)
	$Root.move_child(key_box, subtitle.get_index() + 1)

func _show_tip(keys: String, text: String, seconds: float, hold: bool) -> void:
	_show_subtitle(text, seconds)
	key_hold = hold and keys != ""
	if keys == "":
		_fade_key(0.0, 0.25)
		return
	key_label.text = keys
	if key_tw:
		key_tw.kill()
	key_tw = create_tween()
	key_tw.tween_property(key_box, "modulate:a", 1.0, 0.25)
	key_tw.tween_interval(seconds)
	key_tw.tween_property(key_box, "modulate:a", key_hold_alpha if key_hold else 0.0, 1.0)

func _clear_tip() -> void:
	key_hold = false
	_fade_key(0.0, 0.4)

func _fade_key(to_alpha: float, seconds: float) -> void:
	if key_tw:
		key_tw.kill()
	key_tw = create_tween()
	key_tw.tween_property(key_box, "modulate:a", to_alpha, seconds)

# ---------- 해돋이 결과: 신문 기사 ----------
## 결과 화면은 다음 날 아침 신문 사회면 기사다 (11/18 회의: 언론 보도풍).
## 일기처럼 감상을 늘어놓지 않고, 기사처럼 "언제·어디서·누가·무엇을·얼마나"를 숫자와 이름으로 적는다.
##  제목 / 부제 / 리드(첫 문단: 무슨 일이 있었나) / 본문(구출 인원과 구성, 안에서 쓰러진 사람, 해돋이, 남은 사람, 발전기) / 인용 / 기자 이름
## 이번 밤의 기록은 GameState(fallen, left_by_floor, generator_tried, power_clock)와 마당에 모인 사람에서 읽는다.
## 병원·지역·기자 이름은 설정이 정해지면 인스펙터에서 바꾼다 (쪽지 담당과 맞출 것)
@export var paper_name := "가 람 일 보"
@export var hospital_name := "가람시립병원"
@export var city_name := "가람"           ## 기사 첫머리 【가람=○○○ 기자】에 쓰는 지역 이름
@export var reporter := "정윤서"
@export var paper_color := Color(0.89, 0.86, 0.78)   ## 신문지 색 (오래된 종이)
@export var ink_color := Color(0.12, 0.11, 0.1)
var paper: PanelContainer
var settings: Control          # 설정 창 (ui/settings_panel.gd)
var _was_captured := false     # 지난 프레임에 마우스가 잡혀 있었나 (웹에서 잠금이 풀린 순간을 알아채려고)
var paper_mast: Label
var paper_date: Label
var paper_head: Label
var paper_sub: Label
var paper_body: Label
var paper_by: Label
var paper_hint: Label
var paper_paras: VBoxContainer
var paper_para_label: Callable

## 벽시계 분 → "오전 3시 40분께" (10분 단위로 뭉뚱그린다. 기사는 분 단위까지 알 수 없다)
func _clock_text(m: float) -> String:
	var t := int(round(m / 10.0)) * 10
	var h := t / 60
	var mm := t % 60
	var ampm := "오전" if h < 12 else "오후"
	var hh := h if h <= 12 else h - 12
	return ("%s %d시 %d분께" % [ampm, hh, mm]) if mm != 0 else ("%s %d시께" % [ampm, hh])

## 이름을 기사식으로: "간호사 송현아" → "간호사 송현아 씨", "" (처음 들어간 주인공) → "간호사 A씨"
func _who(n: String) -> String:
	return "야간 근무 간호사 A씨" if n == "" else n + " 씨"

## 층 번호 → 기사에 쓰는 이름
func _floor_place(f: int) -> String:
	match f:
		1: return "1층 병동"
		2: return "2층 수술·중환자동"
		-1: return "지하 기계실"
	return "%s" % GameState.floor_label(f)

## 마당까지 나와 있는 사람(크랭크를 돌리러 내려간 사람 포함)을 환자·보호자·직원으로 나눠 센다
func _rescued_people() -> Dictionary:
	var c := {"환자": 0, "보호자": 0, "직원": 0, "staff_names": []}
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return c
	for lv in main.all_levels():
		for p in main.people_of(lv):
			if not is_instance_valid(p) or p.is_queued_for_deletion():
				continue
			if not (p.waiting or (p.helper and p.counted)):
				continue
			var n: String = p.person_name
			if n.begins_with("환자"):
				c["환자"] += 1
			elif n.begins_with("보호자"):
				c["보호자"] += 1
			else:
				c["직원"] += 1
				c["staff_names"].append(n)
	return c

## 기사 한 편을 만든다: {head, sub, body(문단 배열), by}
func _article() -> Dictionary:
	var out: int = GameState.rescued
	var woke: int = GameState.dawn_cured
	var left: int = GameState.dawn_left
	var r := _rescued_people()
	var fallen: Array = GameState.fallen
	var main := get_tree().get_first_node_in_group("main")
	var powered: Array[String] = []
	if main:
		for f in [-1, 1, 2]:
			if main.levels.has(f) and main.levels[f].powered:
				powered.append(GameState.floor_label(f))
	var body: Array[String] = []
	var head := ""
	var sub := ""
	# 구성: "환자 9명, 보호자 3명, 직원 5명 등 17명"
	var parts: Array[String] = []
	for k in ["환자", "보호자", "직원"]:
		if r[k] > 0:
			parts.append("%s %d명" % [k, r[k]])
	var who_out := ("%s 등 %d명" % [", ".join(parts), out]) if parts.size() > 1 else "%d명" % out

	if GameState.ending == "power":
		var dur := (GameState.power_clock if GameState.power_clock >= 0.0 else GameState.clock_minutes) - 130.0
		head = "꺼진 병원, 손으로 돌린 발전기가 살렸다"
		var took := ("%d시간 %d분" % [int(dur) / 60, int(dur) % 60]) if dur >= 60.0 else "%d분" % int(dur)
		sub = "정전 %s 만에 전 층 불… 남아 있던 %d명도 깨어나" % [took, woke]
		body.append("3일 새벽 2시 10분께 %s%s 전체가 정전된 뒤 어둠 속에 있던 환자와 직원들이 몸이 굳어 움직이지 못하는 일이 벌어졌다. 정전 직후 비상발전기는 작동하지 않았다." % ["", hospital_name])
		body.append("병원 직원들은 헤드램프를 켜고 불 꺼진 병동을 돌며 굳은 사람들을 깨워 %s을 건물 밖 마당으로 데리고 나왔다." % who_out)
		body.append("이어 마당에 모여 있던 이들이 지하 기계실로 내려가 멈춰 있던 비상발전기를 손으로 돌렸다. %s 지하와 1·2층 차단기가 차례로 올라가 병원 전체에 불이 들어왔고, 병동에 남아 있던 %d명도 곧 몸을 움직이기 시작했다." % [_clock_text(GameState.power_clock), woke])
	else:
		head = ("정전 병원서 밤새 %d명 걸어 나와" % out) if out > 0 else "정전 병원, 아무도 나오지 못한 밤"
		if left > 0:
			sub = "원인 모를 ‘굳음’ 증세… 해가 뜬 뒤에도 %d명은 병동에" % left
		else:
			sub = "원인 모를 ‘굳음’ 증세… 해가 뜨자 남은 %d명도 깨어나" % woke
		body.append("3일 새벽 2시 10분께 %s%s 전체가 정전된 뒤 어둠 속에 있던 환자와 직원들이 몸이 굳어 움직이지 못하는 일이 벌어졌다. 비상발전기는 날이 밝을 때까지 돌지 않았다." % ["", hospital_name] if not GameState.generator_tried else "3일 새벽 2시 10분께 %s%s 전체가 정전된 뒤 어둠 속에 있던 환자와 직원들이 몸이 굳어 움직이지 못하는 일이 벌어졌다. 정전 직후 비상발전기는 작동하지 않았다." % ["", hospital_name])
		if out > 0:
			body.append("야간 근무 중이던 직원들이 헤드램프를 켜고 불 꺼진 병동을 돌며 굳은 사람들을 깨웠고, 해가 뜨기 전까지 %s을 건물 밖 마당으로 데리고 나왔다." % who_out)
	# 안에서 쓰러진 사람 (교대)
	if fallen.size() > 0:
		# 쓰러진 사람을 시각·이름·장소로 하나씩 (넷 이상이면 앞의 셋만 적고 나머지는 수로)
		var bits: Array[String] = []
		for i in mini(fallen.size(), 3):
			var f: Dictionary = fallen[i]
			bits.append("%s %s가 %s에서" % [_clock_text(f["clock"]), _who(f["name"]), _floor_place(f["floor"])])
		var t := "구조에 나선 이들도 같은 증세를 피하지 못했다. %s 쓰러졌다." % ", ".join(bits)
		if fallen.size() > 3:
			t += " 이 밖에도 %d명이 더 병동 안에서 쓰러졌다." % (fallen.size() - 3)
		var held := "발전기가 돌 때까지 버텼다" if GameState.ending == "power" else "날이 밝을 때까지 버텼다"
		if fallen.size() == 1:
			t += " 마당에서 무전을 듣고 있던 %s가 무전기를 넘겨받아 뒤이어 들어갔고, %s." % [_who(GameState.player_name), held]
		else:
			t += " 마당에서 무전을 듣던 직원들이 차례로 무전기를 넘겨받아 들어갔고, 마지막으로 들어간 %s는 %s." % [_who(GameState.player_name), held]
		body.append(t)
	if GameState.ending != "power":
		if woke > 0:
			body.append("오전 5시 40분께 해가 뜨자 차광막을 걷은 병실과 마당에 있던 %d명이 스스로 움직이기 시작했다." % woke)
		if left > 0:
			# 창이 없는 층(2층·지하)과 차광막을 못 걷은 1층 병실은 남은 까닭이 달라서 따로 적는다
			var dark: Array[String] = []
			for f in [2, -1]:
				var n: int = GameState.left_by_floor.get(f, 0)
				if n > 0:
					dark.append("%s에 %d명" % [_floor_place(f), n])
			var n1: int = GameState.left_by_floor.get(1, 0)
			var t := ""
			if dark.size() > 0:
				t = "그러나 %s이 여전히 굳은 채 남아 있다. %s 창이 없어 햇빛이 들지 않는다." % [", ".join(dark), "두 곳 모두" if dark.size() > 1 else "이곳은"]
			if n1 > 0:
				t += (" " if t != "" else "그러나 ") + "1층에서도 차광막이 쳐진 병실과 복도에 있던 %d명은 깨어나지 못했다." % n1
			body.append(t)
		if GameState.generator_tried:
			if powered.size() > 0:
				body.append("직원들은 지하 비상발전기를 손으로 돌려 %s 차단기까지 올렸으나 날이 밝기 전에 병원 전체에 불을 켜지는 못했다." % "·".join(powered))
			else:
				body.append("직원들이 지하 기계실로 내려가 비상발전기를 손으로 돌리려 했으나 끝내 불을 켜지 못했다.")
	body.append("보건 당국은 정전과 증세의 관계를 포함해 정확한 원인을 조사하고 있다.")
	body[0] = "【%s=%s 기자】 " % [city_name, reporter] + body[0]
	# 인용: 이름이 있는 직원(구한 사람 중)이 말한다. 없으면 이름을 밝히지 않은 직원
	var speaker := "한 직원은"
	var names: Array = r["staff_names"]
	if names.size() > 0:
		speaker = "구조된 %s는" % (names[0] + " 씨")
	var quote := ""
	if GameState.ending == "power":
		quote = "“불만 켜면 된다고 생각했어요. 그것 말고는 아무 생각도 안 났어요.”"
	elif left == 0:
		quote = "“해가 뜨는 걸 그렇게 기다려 본 적이 없어요.”"
	elif GameState.left_by_floor.get(1, 0) * 2 >= left:
		quote = "“창을 가린 막만 걷었어도… 계속 그 생각을 해요.”"
	else:
		quote = "“위층이랑 지하엔 해가 안 들어요. 거기 남은 사람들은 누가 데리러 가야 해요.”"
	body.append("%s %s라고 말했다." % [speaker, quote])
	return {"head": head, "sub": sub, "body": body, "by": "%s 기자" % reporter}

## 기사를 글자로 (자동 점검, 예전 화면과 같은 쓰임)
func _result_text() -> String:
	var a := _article()
	return "\n".join([paper_name, "1999년 11월 3일 수요일", a["head"], a["sub"], "\n".join(a["body"]), a["by"]])

## 신문지 한 장: 제호, 날짜 줄, 제목, 부제, 본문, 기자 이름. 화면 가운데, 결과 때만 보인다
func _make_paper() -> void:
	paper = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = paper_color
	box.content_margin_left = 44.0
	box.content_margin_right = 44.0
	box.content_margin_top = 26.0
	box.content_margin_bottom = 26.0
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 18
	paper.add_theme_stylebox_override("panel", box)
	paper.custom_minimum_size = Vector2(760, 0)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	paper.add_child(v)
	var bold := FontVariation.new()   # 굵은 글꼴 파일이 없어서 같은 글꼴을 두껍게 그린다 (제호·제목)
	bold.base_font = load("res://fonts/Pretendard-Regular.otf")
	bold.variation_embolden = 0.9
	var mk := func(size: int, align: int, use_bold: bool) -> Label:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", ink_color)
		if use_bold:
			l.add_theme_font_override("font", bold)
		l.horizontal_alignment = align
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		return l
	var rule := func(thick: int) -> void:
		var r := ColorRect.new()
		r.color = ink_color
		r.custom_minimum_size = Vector2(0, thick)
		v.add_child(r)
	paper_mast = mk.call(38, HORIZONTAL_ALIGNMENT_CENTER, true)
	rule.call(3)
	var dl := HBoxContainer.new()   # 날짜 · 면 · 호수를 양 끝과 가운데에
	v.add_child(dl)
	paper_date = mk.call(13, HORIZONTAL_ALIGNMENT_LEFT, false)
	var sec: Label = mk.call(13, HORIZONTAL_ALIGNMENT_CENTER, false)
	var no: Label = mk.call(13, HORIZONTAL_ALIGNMENT_RIGHT, false)
	for l in [paper_date, sec, no]:
		l.reparent(dl)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.text = "사회"
	no.text = "제9412호"
	rule.call(1)
	paper_head = mk.call(30, HORIZONTAL_ALIGNMENT_LEFT, true)
	paper_sub = mk.call(17, HORIZONTAL_ALIGNMENT_LEFT, false)
	paper_sub.add_theme_color_override("font_color", ink_color.lerp(paper_color, 0.25))
	rule.call(1)
	paper_body = mk.call(15, HORIZONTAL_ALIGNMENT_FILL, false)   # 글자를 모아 두는 곳 (자동 점검용). 화면에는 문단별 라벨로 보인다
	paper_body.visible = false
	paper_paras = VBoxContainer.new()
	paper_paras.add_theme_constant_override("separation", 7)
	v.add_child(paper_paras)
	v.move_child(paper_paras, paper_body.get_index())
	paper_para_label = mk
	paper_by = mk.call(14, HORIZONTAL_ALIGNMENT_RIGHT, false)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(paper)
	$Root.add_child(holder)
	$Root.move_child(holder, fader.get_index() + 1)   # 뒤를 덮는 검은 막보다 위
	paper_hint = Label.new()   # 신문 밖, 화면 아래쪽
	paper_hint.text = "F9로 다시 시작"
	paper_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	paper_hint.offset_top = -48.0
	paper_hint.offset_left = -100.0
	paper_hint.offset_right = 100.0
	paper_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$Root.add_child(paper_hint)
	holder.modulate.a = 0.0
	paper_hint.modulate.a = 0.0
	paper.set_meta("holder", holder)

func _fill_paper() -> void:
	var a := _article()
	paper_mast.text = paper_name
	paper_date.text = "1999년 11월 3일 수요일"
	paper_head.text = a["head"]
	paper_sub.text = a["sub"]
	paper_body.text = "\n".join(a["body"])
	for c in paper_paras.get_children():
		c.queue_free()
	for para in a["body"]:
		var l: Label = paper_para_label.call(15, HORIZONTAL_ALIGNMENT_FILL, false)
		# 양끝 맞춤은 문단의 마지막 줄과 한 줄짜리 문단엔 하지 않는다 (글자 사이가 벌어져 보임)
		l.justification_flags = TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_SKIP_LAST_LINE
		l.add_theme_constant_override("line_spacing", 2)
		l.text = para
		l.reparent(paper_paras)
	paper_by.text = ""   # 기자 이름은 첫 문단 머리표【가람=○○○ 기자】에 있다
	paper_by.visible = false

# ---------- 매 프레임 ----------
func _process(dt: float) -> void:
	# 웹: 브라우저가 Esc를 먼저 가져가 마우스 잠금만 풀고 게임에는 키를 안 넘겨 줄 때가 있다.
	# 잠겨 있던 마우스가 풀린 순간을 보고 설정 창을 연다 (다른 탭으로 갔다 왔을 때도 멈춘 채로 기다린다)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if OS.has_feature("web") and _was_captured and not captured and _can_open_settings() and not (intro.visible and not GameState.intro_seen):
		settings.open()
	_was_captured = captured
	if player == null:
		player = get_tree().get_first_node_in_group("player")
		return
	# 굳음: 화면이 갑자기 튀지 않게 천천히 따라간다
	stiff_shown = lerpf(stiff_shown, player.stiff / 100.0, minf(1.0, dt * 3.0))
	screen_mat.set_shader_parameter("stiff", stiff_shown)
	screen_mat.set_shader_parameter("grab", clampf(player.grab_cooldown / 1.2, 0.0, 1.0))
	screen_mat.set_shader_parameter("aspect", get_viewport().get_visible_rect().size.aspect())
	cracks.amount = stiff_shown
	# 스태미나 막대 (PEAK식): 최대치를 굳음·부상이 깎는다
	stamina_bar.stamina = player.stamina
	stamina_bar.max_stamina = player.max_stamina()
	stamina_bar.stiff_part = player.stiff * player.stiff_to_max
	stamina_bar.injury = player.injury
	stamina_bar.winded = player.winded
	stamina_bar.bandages = player.bandages
	var items: Array[String] = ["랜턴 %d" % player.lanterns_held, "케미라이트 %d" % player.chemlights, "붕대 %d" % player.bandages]
	if player.keys > 0:
		items.append("열쇠")
	stamina_bar.items_text = "  ·  ".join(items)
	stamina_bar.bandage_k = player.bandage_t / player.bandage_seconds
	stamina_bar.visible = not GameState.ui_blocking and not GameState.night_over   # 시작 연출·쪽지·결과 화면에서는 숨김
	key_box.visible = stamina_bar.visible

	# 개발용 상태 표시 (F1, 에디터에서 실행할 때만). 플레이어에게는 숫자를 보여주지 않는다
	var lamp = player.headlamp
	var tab := OS.is_debug_build() and Input.is_action_pressed("status")
	status.modulate.a = 1.0 if tab else 0.0
	status.battery = lamp.battery
	status.lamp_on = lamp.is_on()
	status.lanterns = player.lanterns_held
	status.lanterns_max = player.lanterns_held + player.placed_lanterns.size()
	status.show_counts = tab
	var cm := int(GameState.clock_minutes)
	var lv = get_tree().get_first_node_in_group("level")
	status.counts_text = (GameState.floor_label(GameState.floor_no) + "   ") + "구출 %d/%d   차광막 %d/%d   케미 %d   초점 %d%%   %d:%02d   홀 충전 %d" % [GameState.rescued, GameState.need_rescue, GameState.curtains_open, GameState.curtains_total, player.chemlights, int(lamp.zoom * 100), cm / 60, cm % 60, int(lv.hall_reserve) if lv else 0]

	var t: Node = player.looking_at()
	hint.text = t.get_hint() if t and t.has_method("get_hint") and not GameState.ui_blocking else ""
	if GameState.night_over:
		# 해돋이: 잠깐 창밖이 밝아지는 걸 보여 준 뒤 결과가 천천히 떠오른다
		if result_t == 0.0:
			_fill_paper()   # 해가 뜬 순간 한 번만 쓴다 (숫자가 이후에 바뀌지 않게)
		result_t += dt
		center.text = ""
		var k := clampf((result_t - 2.0) / 1.5, 0.0, 1.0)
		paper.get_meta("holder").modulate.a = k
		paper_hint.modulate.a = k
		fader.modulate.a = k * 0.82   # 신문 뒤를 어둡게 덮는다
	elif GameState.game_over:
		center.text = "몸이 움직이지 않는다\n\n무전기에서 누군가 부르지만\n마당에는 들어올 직원이 없다\n\nF9로 다시 시작"
	elif GameState.won:
		center.text = "1층 확보\n구출 %d명\n\nF9로 다시 시작" % GameState.rescued
	else:
		center.text = ""

## 화면을 검게 덮었다(1) 걷었다(0) 한다. await로 끝날 때까지 기다릴 수 있다 (main.gd 층 이동)
func fade(to_alpha: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(fader, "modulate:a", to_alpha, seconds)
	await tw.finished
