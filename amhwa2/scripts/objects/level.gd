@tool
extends Node3D
class_name Level
## 레벨(층 하나): 벽 배치(글자 지도)와 칸 단위 길찾기를 담당한다.
## 에디터에서도 돈다(@tool): 층 씬을 열면 지도대로 벽·바닥·천장이 보이고, Wall Map을 고치면 바로 다시 그린다.
##   에디터에서 그린 벽은 씬 파일에 저장되지 않는다(실행할 때마다 지도에서 새로 만듦). 충돌·길찾기는 게임에서만 만든다.
## 석상·문·차광막 같은 오브젝트는 씬 안에 직접 배치한다(에디터에서 끌어다 놓기).
## 지도 문자: # 벽, W 창문이 있는 벽(차광막 씬이 창 구멍을 그림), , 야외(천장 없음, 달빛),
##           v 아래층으로 내려가는 계단 구멍(바닥 없음, 못 걸어감), 나머지는 실내 바닥.
## 층이 여럿이면 main.tscn의 Floors 아래에 층 씬을 다 넣어 두고, 게임에서는 main.gd가 플레이어가 있는 층만 트리에 붙인다.
## 층 씬은 scenes/floors/에 둔다. 층의 원점은 늘 (0, 0, 0)이다 (층마다 같은 좌표를 쓴다).

const TS := 2.0
const WALL_H := 3.0

@export_multiline var wall_map := "":
	set(v):
		wall_map = v
		if Engine.is_editor_hint() and is_inside_tree():
			_editor_preview()   # 에디터에서 지도를 고치면 바로 다시 그린다
@export var floor_no := 1                      ## 몇 층인가. 1 = 1층, 2 = 2층, -1 = 지하 1층 (main.gd가 층을 찾을 때 씀)
@export var entrance_tile := Vector2i(4, 16)   ## 플레이어가 쉬는 곳(엘리베이터 홀). 몸이 풀리고 배터리가 찬다. (-1, -1)이면 이 층엔 쉴 곳이 없음
@export var exit_tile := Vector2i(-1, -1)      ## 구한 사람이 건물 밖으로 나가는 곳(1층 현관 밖). 없으면 entrance_tile
## 0이 아니면: 이 층에는 바깥 출구가 없고, 구한 사람은 그 층으로 가는 비상계단(가까운 쪽)으로 걸어가 그 층에 나타난다.
## 2층·3층·지하는 1로 둔다. 출구 칸은 계단(stairs.tscn)의 Arrive Tile에서 알아서 찾는다.
@export var exit_floor := 0
## 처음 이 층에 올라왔을 때 주인공이 하는 생각 (비우면 없음)
@export_multiline var arrive_thought := ""
## 배터리 총량(이 층에서 쓸 수 있는 헤드램프 배터리 전부) = 처음 100 + hall_reserve + 예비 배터리 개수 × battery_amount.
## 한 사람 구하는 데 약 100이 든다고 보고(풀기 50 + 오가는 길 50) 27명 중 6~8명만 구할 수 있게 맞췄다.
## 엘리베이터 홀의 충전은 정전 뒤 엘리베이터 비상 축전지에 남은 전기라 끝이 있다.
@export var hall_reserve := 300.0          ## 홀 충전에 남은 양 (배터리 %로 셈)
@export var hall_charge_rate := 12.0       ## 홀에서 쉴 때 초당 차는 양
@export_range(0.0, 1.0) var statue_grab_ratio := 0.3   ## 이 층 석상 중 어둠 속에서 붙잡는 석상의 비율 (person.gd grabber)
@export var battery_amount := 60.0         ## 뒤져서 찾는 예비 배터리 하나가 채우는 양 (loot = "battery"인 소품 6곳)
@export var wall_material: StandardMaterial3D     ## 벽 한 면(2m × 3m)에 한 장씩 붙는 텍스처
@export var floor_material: StandardMaterial3D    ## 바닥 한 칸에 한 장
@export var ceiling_material: StandardMaterial3D  ## 천장 한 칸에 한 장
@export var facade_material: StandardMaterial3D   ## 바깥에서 보이는 외벽 면
@export var outdoor_material: StandardMaterial3D  ## 야외 바닥 한 칸에 한 장

var rows: PackedStringArray
var size := Vector2i.ZERO
## 발전기가 돌고 이 층의 차단기를 올리면 true. 층 전체가 밝아진다: 실내 어디든 빛 판정이 켜지고(석상이 깨어나고
## 광인은 정신이 돌아온다), 플레이어의 몸도 굳지 않는다. 빛 약속("light_source" 그룹 + light_value)은 다른 빛과 같다.
var powered := false
var protects_body := true
@export var power_light_value := 0.85      ## 불이 들어온 층의 빛 판정값
@export var power_lamp_energy := 1.3       ## 천장등 하나의 밝기 (화면에 보이는 것만)
var _power_lamps: Array[Node] = []
var astar := AStarGrid2D.new()

func _ready() -> void:
	if Engine.is_editor_hint():
		_editor_preview()
		return
	add_to_group("level")
	_parse()
	_build_walls()
	_batch_props()
	refresh_nav.call_deferred()

func _parse() -> void:
	# Windows에서 git으로 받으면 줄바꿈이 \r\n이 되므로 \r을 지우고 나눈다 (안 지우면 줄 길이가 1 늘어나 범위 밖 오류)
	rows = wall_map.replace("\r", "").strip_edges().split("\n")
	size = Vector2i(rows[0].length(), rows.size())

## 에디터 미리보기: 전에 그린 벽을 지우고 지도대로 다시 그린다 (씬에 저장되지 않는 노드들)
var _preview: Array[Node] = []
func _editor_preview() -> void:
	for n in _preview:
		if is_instance_valid(n):
			n.free()
	_preview.clear()
	if wall_map.strip_edges() == "":
		return
	_parse()
	var before := get_child_count()
	_build_walls()
	for i in range(before, get_child_count()):
		_preview.append(get_child(i))

## 소품 합치기 (성능): 소품 수백 개를 구역(batch_region m 단위)·재질별로 메시 몇 개로 합친다.
## 소품마다 따로 그리면 그리는 횟수(draw call)가 수백 번이라 웹에서 버벅인다. 소품의 충돌·뒤지기는 그대로 남고
## 겉모습만 합친 메시로 바뀐다 (소품은 움직이지 않으니 괜찮다). 에디터에서는 합치지 않는다.
@export var batch_region := 12.0
@export var batch_view_range := 40.0   ## 합친 구역이 이보다 멀면 그리지 않음 (어차피 어둠 속)
func _batch_props() -> void:
	var props := get_node_or_null("Props")
	if props == null:
		return
	var groups := {}   # Vector2i 구역 -> {재질: SurfaceTool}
	var done: Array[MeshInstance3D] = []
	for p in props.get_children():
		for mi in p.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var xf: Transform3D = mi.global_transform
			var key := Vector2i(floori(xf.origin.x / batch_region), floori(xf.origin.z / batch_region))
			if not groups.has(key):
				groups[key] = {}
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(s)
				if not groups[key].has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[key][mat] = st
				groups[key][mat].append_from(mi.mesh, s, xf)
			done.append(mi)
	var root := Node3D.new()
	root.name = "PropBatches"
	add_child(root)
	for key in groups:
		var am := ArrayMesh.new()
		for mat in groups[key]:
			var st: SurfaceTool = groups[key][mat]
			st.set_material(mat)
			st.commit(am)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.visibility_range_end = batch_view_range
		root.add_child(mi)
	for mi in done:
		mi.get_parent().remove_child(mi)
		mi.queue_free()

## 차단기를 올렸다: 이 층에 불이 들어온다 (main.gd power_floor)
func power_on() -> void:
	if powered:
		return
	powered = true
	add_to_group("light_source")
	# 천장등: 가벼운 렌더러라 그림자 없는 등 몇 개만 복도·방에 띄엄띄엄 단다. 전체 밝기는 main.gd가 주변광으로 올린다
	var n := 0
	for y in range(1, size.y - 1, 3):
		for x in range(2, size.x - 1, 5):
			var t := Vector2i(x, y)
			if n >= 14 or rows[y][x] == "#" or rows[y][x] == "W" or rows[y][x] == "," :
				continue
			var l := OmniLight3D.new()
			l.light_color = Color(0.95, 1.0, 0.95)
			l.omni_range = 9.0
			l.light_energy = power_lamp_energy
			l.shadow_enabled = false
			l.position = tile_center(t, WALL_H - 0.3)
			add_child(l)
			_power_lamps.append(l)
			n += 1

func power_off() -> void:   # 자동 점검용 (게임에서는 한 번 켜지면 안 꺼진다)
	powered = false
	remove_from_group("light_source")
	for l in _power_lamps:
		l.queue_free()
	_power_lamps.clear()

func light_value(target: Vector3, _exclude: Array[RID]) -> float:
	if not powered:
		return 0.0
	var t := to_tile(target)
	if t.x < 0 or t.y < 0 or t.x >= size.x or t.y >= size.y or rows[t.y][t.x] == "#" or rows[t.y][t.x] == "W":
		return 0.0
	return power_light_value

## 이 층의 계단들 (stairs.tscn). 층 씬 바로 아래에 둔다
func stairs() -> Array:
	var out := []
	for c in get_children():
		if c.get("arrive_tile") != null and c.get("to_floor") != null:
			out.append(c)
	return out

func _build_walls() -> void:
	# 충돌: 벽 칸마다 상자 하나 (게임에서만. 에디터 미리보기는 겉모습만)
	var editor := Engine.is_editor_hint()
	var shape := BoxShape3D.new()
	shape.size = Vector3(TS, WALL_H, TS)
	var walls := StaticBody3D.new()
	if not editor:
		walls.name = "Walls"
		walls.collision_layer = GameState.LAYER_WALL
		walls.collision_mask = 0
		add_child(walls)
	# 그래픽: 바닥 쪽으로 드러난 벽 면만 사각형으로 만든다 (텍스처가 면마다 한 장씩 정확히 붙음)
	# 면은 구역(surface_region m)별로 나눠 메시를 만든다. 층 전체를 메시 하나로 만들면, 가벼운 렌더러는
	# 물체 하나에 비치는 빛 개수에 한도가 있어서(max_lights_per_object) 빛이 여럿 모이면 일부가 바닥·벽에서 통째로 빠진다
	# (랜턴 둘 + 케미라이트 몇 개면 넘는다 → 케미라이트나 랜턴 빛이 "묻혀" 안 보이던 버그, 12/2)
	_surf.clear()
	for y in size.y:
		for x in size.x:
			var x0 := x * TS
			var x1 := x0 + TS
			var z0 := y * TS
			var z1 := z0 + TS
			var c := rows[y][x]
			if c == ",":
				_quad(_st(GROUND, x, y), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
				continue
			if c == "v":   # 계단 구멍: 바닥 없이 천장만 (구멍 안은 stair_down 소품이 그림)
				_quad(_st(CEIL, x, y), Vector3(x0, WALL_H, z1), Vector3(x1, WALL_H, z1), Vector3(x1, WALL_H, z0), Vector3(x0, WALL_H, z0), Vector3.DOWN)
				continue
			if c != "#" and c != "W":
				_quad(_st(FLOOR, x, y), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
				_quad(_st(CEIL, x, y), Vector3(x0, WALL_H, z1), Vector3(x1, WALL_H, z1), Vector3(x1, WALL_H, z0), Vector3(x0, WALL_H, z0), Vector3.DOWN)
				continue
			if not editor:
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.position = tile_center(Vector2i(x, y), WALL_H * 0.5)
				walls.add_child(cs)
			if c == "W":
				continue   # 창문 벽: 면은 차광막 씬(curtain.gd)이 창 구멍과 함께 그린다
			var h := WALL_H
			# 이웃이 야외면 외벽 재질, 실내면 실내 벽 재질
			if _open(x, y + 1):  # 남쪽 면
				_quad(_side(x, y + 1, x, y), Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.BACK)
			if _open(x, y - 1):  # 북쪽 면
				_quad(_side(x, y - 1, x, y), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD)
			if _open(x + 1, y):  # 동쪽 면
				_quad(_side(x + 1, y, x, y), Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT)
			if _open(x - 1, y):  # 서쪽 면
				_quad(_side(x - 1, y, x, y), Vector3(x0, h, z0), Vector3(x0, h, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3.LEFT)
	if editor:
		walls.free()   # 에디터에서는 충돌이 필요 없다
	var mats := {WALL: wall_material, FLOOR: floor_material, CEIL: ceiling_material, FACADE: facade_material, GROUND: outdoor_material}
	var names := {WALL: "WallMesh", FLOOR: "FloorMesh", CEIL: "CeilingMesh", FACADE: "FacadeMesh", GROUND: "GroundMesh"}
	var root := Node3D.new()
	root.name = "Surfaces"
	add_child(root)
	for key in _surf:
		if mats[key.x] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [names[key.x], key.y, key.z]
		mi.mesh = _surf[key].commit()
		mi.material_override = mats[key.x]
		root.add_child(mi)
	_surf.clear()

## 면 종류 kind, 칸 (x, y)가 속한 구역의 SurfaceTool. 에디터 미리보기는 나누지 않는다 (종류별 하나)
enum { WALL, FLOOR, CEIL, FACADE, GROUND }
@export var surface_region := 16.0   ## 벽·바닥·천장 메시를 나누는 구역 크기(m). 작을수록 구역당 빛은 줄고 그리는 횟수는 는다
var _surf := {}   # Vector3i(종류, 구역 x, 구역 y) → SurfaceTool
func _st(kind: int, x: int, y: int) -> SurfaceTool:
	var key := Vector3i(kind, 0, 0)
	if not Engine.is_editor_hint() and surface_region > 0.0:
		key = Vector3i(kind, floori(x * TS / surface_region), floori(y * TS / surface_region))
	if not _surf.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surf[key] = st
	return _surf[key]

func _open(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size.x and y < size.y and rows[y][x] != "#" and rows[y][x] != "W"

## 벽 칸 (wx, wy)의 면 중 이웃 (x, y) 쪽을 보는 면: 이웃이 야외면 외벽 재질, 실내면 실내 벽 재질
func _side(x: int, y: int, wx: int, wy: int) -> SurfaceTool:
	return _st(FACADE if rows[y][x] == "," and facade_material else WALL, wx, wy)

## a 왼쪽 위, b 오른쪽 위, c 오른쪽 아래, d 왼쪽 아래 (바라보는 쪽 기준)
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var v := [a, b, c, d]
	for i in [0, 1, 2, 0, 2, 3]:   # Godot은 시계 방향이 앞면
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(v[i])

## 홀에서 쉬며 충전: 비상 축전지에서 꺼내 준 만큼 돌려준다. 다 쓰면 0
func draw_hall_charge(want: float) -> float:
	var got := minf(want, hall_reserve)
	hall_reserve -= got
	return got

## 구한 사람이 가는 곳. 바깥 출구가 없는 층(exit_floor)이면 exit_floor로 가는 계단 중 from에서 가까운 쪽
func rescue_tile(from := Vector2i(-1, -1)) -> Vector2i:
	if exit_floor != 0:
		var best := Vector2i(-1, -1)
		for s in stairs():
			if s.to_floor == exit_floor and (best.x < 0 or from.x < 0 or from.distance_to(s.arrive_tile) < from.distance_to(best)):
				best = s.arrive_tile
		if best.x >= 0:
			return best
	return exit_tile if exit_tile.x >= 0 else entrance_tile

## 이 층에 쉴 곳(몸이 풀리고 충전되는 엘리베이터 홀)이 있나
func has_rest() -> bool:
	return entrance_tile.x >= 0

## 구한 사람이 "출구 근처"로 여기는 곳: 쉴 곳이 있으면 거기, 없으면 가까운 출구
func home_tile(from := Vector2i(-1, -1)) -> Vector2i:
	return entrance_tile if has_rest() else rescue_tile(from)

## 야외 칸(지도의 ,)인가
func is_outdoor(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < size.x and t.y < size.y and rows[t.y][t.x] == ","

func tile_center(t: Vector2i, y := 0.0) -> Vector3:
	return Vector3(t.x * TS + TS * 0.5, y, t.y * TS + TS * 0.5)

func to_tile(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / TS)), int(floor(p.z / TS)))

## 구출된 사람이 기다릴 자리: 레벨의 WaitSpots 노드 아래 Marker3D들 (먼저 온 사람이 먼저 차지)
var _used_spots := 0
func take_wait_spot() -> Vector3:
	var spots := get_node_or_null("WaitSpots")
	if spots and _used_spots < spots.get_child_count():
		_used_spots += 1
		return spots.get_child(_used_spots - 1).global_position
	# 자리가 다 찼으면 출구 바깥 마당에 줄지어 선다 (예전엔 엘리베이터 홀로 돌아가는 버그가 있었음)
	var extra := _used_spots - (spots.get_child_count() if spots else 0)
	_used_spots += 1
	var base := tile_center(rescue_tile())
	return base + Vector3(3.0 + (extra % 6) * 1.3 + randf_range(-0.2, 0.2), 0, 3.0 + (extra / 6) * 1.3 + randf_range(-0.2, 0.2))

## 지나갈 수 있는 칸인가: 벽이 아니고, "blocker" 그룹(석상, 닫힌 문 등)이 서 있지 않은 칸
func is_walkable(t: Vector2i) -> bool:
	if t.x < 0 or t.y < 0 or t.x >= size.x or t.y >= size.y:
		return false
	if rows[t.y][t.x] == "#" or rows[t.y][t.x] == "W" or rows[t.y][t.x] == "v":
		return false
	for b in get_tree().get_nodes_in_group("blocker"):
		if to_tile(b.global_position) == t:
			return false
	return true

## 석상이 생기거나 문이 열리고 닫힐 때 호출
func refresh_nav() -> void:
	if not is_inside_tree():
		return   # 플레이어가 없는 층: 돌아올 때 main.gd가 다시 부른다
	astar.region = Rect2i(Vector2i.ZERO, size)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	for y in size.y:
		for x in size.x:
			astar.set_point_solid(Vector2i(x, y), not is_walkable(Vector2i(x, y)))

func next_step(from: Vector2i, to: Vector2i) -> Variant:
	if astar.is_point_solid(to) or astar.is_point_solid(from):
		var p0 := astar.get_id_path(from, to, true)
		return p0[1] if p0.size() > 1 else null
	var p := astar.get_id_path(from, to)
	return p[1] if p.size() > 1 else null
