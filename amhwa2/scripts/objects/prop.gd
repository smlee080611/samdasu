extends StaticBody3D
## 병원 소품(침대, 휠체어, 링거대, 칸막이, 카트, 사물함, 책상, 선반) 공통.
## blocks_path를 켜면 그 칸은 광인·구출된 사람이 지나가지 못한다(길찾기에서 막힘).
## 소품은 벽 레이어라 빛을 가리고 그림자를 만든다.
## loot가 비어 있지 않으면 E를 길게 눌러 뒤질 수 있다 (뒤지는 동안 움직일 수 없음):
##   "battery" 헤드램프 배터리, "chem" 케미라이트 2개, "bandage" 붕대 1개, "empty" 아무것도 없음

@export var blocks_path := false
@export var loot := ""   ## "", "empty", "battery", "chem", "bandage"
@export var search_seconds := 1.4
var searched := false
var _rummage_played := false
var _rummage: Node           # 지금 나고 있는 뒤지는 소리. 손을 떼면 끈다
var _refused := false        # 주머니가 꽉 차 못 챙겼다: E를 뗄 때까지 같은 말을 되풀이하지 않는다

func _ready() -> void:
	if blocks_path:
		add_to_group("blocker")
	MeshMerge.merge(self)

func hold(seconds: float) -> bool:
	if loot == "" or searched or _refused:
		return false
	if not _rummage_played:
		_rummage_played = true
		# 뒤지다 말고 손을 떼면 소리도 끊는다. 예전엔 소리가 끝까지 남아서, E를 톡톡 끊어 누르거나
		# 시선이 잠깐 벗어났다 돌아오면 뒤지는 소리가 여러 겹으로 겹쳐 들렸다 (12/2 플테)
		Sfx.stop(_rummage)
		_rummage = Sfx.play_at("rummage", global_position + Vector3.UP * 0.6, -4.0)
	if seconds < search_seconds:
		return false
	var p = get_tree().get_first_node_in_group("player")
	# 주머니가 꽉 찼으면 못 챙긴다 (그대로 남아 있어 나중에 다시 올 수 있음)
	if (loot == "chem" and p.chemlights >= p.max_chemlights) or (loot == "bandage" and p.bandages >= p.max_bandages):
		# 무엇이 꽉 찼는지 말해 준다 (예전엔 "더 넣을 주머니가 없다"뿐이라 왜 못 챙기는지 알기 어려웠다)
		if loot == "chem":
			GameState.say("케미라이트가 있다. 하지만 이미 %d개, 더는 못 든다. 던져서 쓰고 다시 오자." % p.max_chemlights)
		else:
			GameState.say("붕대가 있다. 하지만 이미 %d개, 더는 못 든다. 여기 두고 간다." % p.max_bandages)
		_refused = true
		return true
	searched = true
	match loot:
		"battery":
			var level := get_tree().get_first_node_in_group("level") as Level
			p.headlamp.recharge(level.battery_amount if level else 50.0)
			Sfx.play("click")
			GameState.say("예비 배터리. 램프가 다시 밝아진다.")
		"chem":
			p.chemlights = mini(p.max_chemlights, p.chemlights + 2)
			p._update_hand_stick()
			Sfx.play("snap", -10.0)
			GameState.say("케미라이트 두 개.")
		"bandage":
			p.bandages += 1
			Sfx.play("thud", -14.0)   # (뒤지는 소리를 한 번 더 내면 앞의 것과 겹친다)
			GameState.say("붕대 한 롤. (C를 길게 눌러 감기)")
		_:
			GameState.say("아무것도 없다.")
	return true

func release(_seconds: float) -> void:
	_rummage_played = false
	_refused = false
	if not searched:
		Sfx.stop(_rummage)   # 다 뒤지기 전에 손을 뗐다
	_rummage = null

func get_hint() -> String:
	if loot == "" or searched:
		return ""
	return "E 길게 · 뒤지기"
