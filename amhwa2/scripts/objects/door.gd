extends StaticBody3D
## 병실 문. E를 누를 때마다 살짝 열림(틈) → 활짝 열림 → 닫힘 순서로 바뀐다.
## (예전엔 E를 누르고 있는 만큼 열렸는데, 손이 바쁜 상황에서 원하는 만큼 맞추기 어려워 단계식으로 바꿨다)
## 열린 정도(amount 0~1)에 따라:
##  - 닫힘(< CRACK): 빛도 사람도 막음 (벽 레이어, "blocker")
##  - 틈(CRACK ~ PASS): 빛은 새어 들어가고, 사람은 못 지나감 (플레이어도 못 지나감)
##  - 열림(≥ PASS): 지나갈 수 있음
## 칸 단위 길찾기는 "지나갈 수 있나"만 본다. 각도는 따로 연속값이다.
## 자식 노드: CollisionShape3D, Mesh(Front, Back)

const CRACK := 0.08
const PASS := 0.6
const LAYER_DOOR_BLOCK := 16     ## 틈일 때: 플레이어만 막고 빛은 통과시키는 충돌 레이어 (5번)

@export var open := false        ## 처음에 활짝 열려 있는지
@export var sideways := false    ## 문이 동서로 놓였으면 체크(90도 회전)
@export var crack_amount := 0.25 ## 한 번 눌렀을 때 열리는 정도 (틈: 빛은 새고 사람은 못 지나감)
## 잠긴 문 (약품실, 창고): 직원 열쇠가 있어야 열린다. 열쇠는 구한 직원이 건네준다(person.gd gift = "key").
## 한 번 열면 계속 열려 있다. 공포 사건 등 스크립트로는 열리지 않는다
@export var locked := false
## 닫을 때 문틀로 치는 깊이(m): 문짝 면에서 이 거리 안에 몸이 있으면 걸려서 못 닫는다.
## (예전엔 문이 놓인 칸 2m 전체를 문틀로 쳐서, 방에서 막 나와 돌아선 자리(문에서 1m 안)에서는 문이 안 닫혔다)
@export var frame_depth := 0.55

@onready var mesh: Node3D = $Mesh
var amount := 0.0
var shown := 0.0                 # 화면에 보이는 각도 (부드럽게 따라감)
var _passable := false
var _closing := false
var _leaf: CollisionShape3D      # 활짝 열린 문짝 자리의 충돌(상호작용 전용): 열린 문짝을 보고 E를 눌러도 닫히게

func _ready() -> void:
	add_to_group("door")
	if sideways:
		rotation.y = PI * 0.5
	amount = 1.0 if open else 0.0
	shown = amount
	# 활짝 열린 문짝은 경첩(-x) 쪽에서 +z로 2m 뻗는다. 예전엔 충돌이 문틀 자리에만 있어서, 눈앞의 열린 문짝을 보고
	# E를 눌러도 아무 일이 없었다 (문짝이 뻗어 나온 쪽에서 닫으려던 사람은 "안 닫힌다"고 느낌)
	_leaf = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.16, 3.0, 2.0)
	_leaf.shape = box
	_leaf.position = Vector3(-0.92, 1.5, 1.0)
	_leaf.disabled = true
	add_child(_leaf)
	_apply(true)

func _process(dt: float) -> void:
	if _closing:
		amount = maxf(0.0, amount - dt * 2.5)
		if amount <= 0.0:
			_closing = false
			Sfx.play_at("door_close", global_position + Vector3.UP * 1.5)
		_apply()
	shown = lerpf(shown, amount, minf(1.0, dt * 10.0))
	var a := shown * PI * 0.5
	mesh.rotation.y = -a
	mesh.position = Vector3(-1.0 + cos(a), mesh.position.y, sin(a))

## E 한 번 (player.gd), 스크립트(공포 사건, 자동 점검)도 같은 순서를 쓴다:
## 닫힘 → 틈 → 활짝 → 닫힘. 화면에 보이는 각도(shown)는 _process에서 부드럽게 따라간다
func interact(_by: Node) -> void:
	if locked:
		if _by == null or _by.get("keys") == null or _by.keys <= 0:
			if _by != null:
				Sfx.play_at("door_close", global_position + Vector3.UP * 1.5, -10.0)
				GameState.say("잠겨 있다. 직원 열쇠가 있어야 한다.")
			return
		locked = false
		Sfx.play("click", -4.0)
		GameState.say("열쇠가 맞는다.")
	_closing = false
	if amount < CRACK:
		amount = crack_amount
		Sfx.play_at("door_open", global_position + Vector3.UP * 1.5, -8.0)
		_apply()
	elif amount < 0.98:
		amount = 1.0
		Sfx.play_at("door_open", global_position + Vector3.UP * 1.5)
		_apply()
	else:
		_try_close()
	open = amount >= PASS

## 이 위치의 몸이 문틀에 걸리나 (문짝 면에서 frame_depth 안, 문 너비 안)
func _in_frame(pos: Vector3) -> bool:
	var lp := to_local(pos)
	return absf(lp.z) < frame_depth and absf(lp.x) < 1.15

func _try_close() -> void:
	var level := get_tree().get_first_node_in_group("level") as Level
	var t := level.to_tile(global_position)
	var coming: Array = []
	for p in get_tree().get_nodes_in_group("person"):
		if not level.is_ancestor_of(p):
			continue
		if _in_frame(p.global_position):
			GameState.say("문틀에 뭔가 걸려 있다.")
			return
		if p.target == t and p.tile != t:
			coming.append(p)
		elif p.tile == t and p.target != t and to_local(p.global_position).z * to_local(level.tile_center(p.target)).z < 0.0:
			GameState.say("문틀에 뭔가 걸려 있다.")   # 문 칸에서 문짝 면을 막 넘어가려는 사람
			return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _in_frame(player.global_position):
		GameState.say("문틀에 서 있어서 닫을 수가 없다.")
		return
	# 문 칸으로 막 발을 떼던 사람은 닫히는 문 앞에서 제자리로 돌아선다 (닫힌 문 속으로 걸어 들어가지 않게)
	for p in coming:
		p.target = p.tile
	amount = 0.0
	_closing = false
	Sfx.play_at("door_close", global_position + Vector3.UP * 1.5)
	_apply()

func _apply(force := false) -> void:
	var closed := amount < CRACK
	var passable := amount >= PASS
	open = passable
	if closed:
		collision_layer = GameState.LAYER_WALL | GameState.LAYER_INTERACT
	elif not passable:
		collision_layer = GameState.LAYER_INTERACT | LAYER_DOOR_BLOCK
	else:
		collision_layer = GameState.LAYER_INTERACT
	if _leaf:
		_leaf.disabled = not passable
	if passable:
		remove_from_group("blocker")
	else:
		add_to_group("blocker")
	if force or passable != _passable:
		_passable = passable
		var level = get_tree().get_first_node_in_group("level")
		if level and level.astar.region.size != Vector2i.ZERO:
			level.refresh_nav()

func get_hint() -> String:
	if locked:
		var p = get_tree().get_first_node_in_group("player")
		if p and p.keys <= 0:
			GameState.first("locked_door")
		return "E · 열쇠로 열기" if p and p.keys > 0 else "잠겨 있다"
	if amount >= 0.98:
		return "E · 문 닫기"
	if amount > CRACK:
		return "E · 활짝 열기"
	return "E · 살짝 열기"
