extends Node
## 스크린샷: godot --path . -- shot <파일명> <x> <y> <각도> [pitch] [freeze]
## 추가 옵션(어디든): power (그 층에 불), crank (발전기 돌리는 중, 돕는 사람 3명이 크랭크 앞에 섬), ending (발전기 엔딩 기사), dawnend (해돋이 엔딩 기사, 교대 2번), injury=30 stamina=40 bandages=2 (스태미나 막대), floor=2 (그 층에서 찍기), lamps (그 층 수술등을 모두 켜기), dawn=0.9 (밤이 그만큼 지난 하늘·시계), battery=15, rescued=3, stiff=70 (굳음 고정), note (첫 쪽지 열기), intro (시작 연출 찍기), grab (붙잡힘), tip=2 (튜토리얼 그 단계의 안내, 0부터), settings (설정 창), bright=1.4 (화면 밝기)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("shot")
	var out := args[i + 1]
	var player = get_tree().get_first_node_in_group("player")
	if not "empty" in args:   # 기본은 보급품을 챙긴 상태로 찍는다 ("empty"를 주면 빈손 그대로)
		player.lanterns_held = 2
		player.chemlights = 5
		player.bandages = 1
		player.set_baton(true)
		player._update_hand_stick()
		player.pocket_t = 0.0
	for a in args:
		if a.begins_with("floor="):
			var main = get_tree().get_first_node_in_group("main")
			main.switch_level(main.levels[int(a.substr(6))])
	for k in 3:
		await get_tree().process_frame
	var level: Level = get_tree().get_first_node_in_group("level")
	if "power" in args:      # 그 층에 불이 들어온 모습
		get_tree().get_first_node_in_group("main").power_floor(level.floor_no)
	if "crank" in args:      # 발전기를 돌리는 중 (전구가 껌뻑임)
		for gnode in get_tree().get_nodes_in_group("generator"):
			gnode.cranking = true
			gnode.set_process(false)
			for k in gnode.crank_tiles.size():   # 크랭크 돌리는 사람 (자세 확인용)
				var h = load("res://scenes/person.tscn").instantiate()
				h.person_name = "간호사 확인%d" % k
				h.state = h.State.CURED
				h.helper = true
				h.counted = true
				h.crank_tile = gnode.crank_tiles[k]
				h.generator = gnode
				level.get_node("People").add_child(h)
				h.position = level.tile_center(gnode.crank_tiles[k])
	if "ending" in args:     # 발전기 엔딩 기사
		GameState.rescued = 9
		GameState.clock_minutes = 297.0   # 오전 4시 57분쯤 불이 들어온 것으로
		get_tree().get_first_node_in_group("main").power_ending()
	if "dawnend" in args:   # 해돋이 엔딩 기사 (예시 숫자)
		GameState.rescued = 17
		GameState.generator_tried = true
		GameState.fallen = [{"name": "", "clock": 221.0, "floor": 2}, {"name": "간호사 송현아", "clock": 286.0, "floor": -1}]
		GameState.player_name = "경비 유재훈"
		get_tree().get_first_node_in_group("night").set_progress(0.99999)
	if "lamps" in args:
		for l in get_tree().get_nodes_in_group("surgical_light"):
			l.charge = 60.0
	player.global_position = level.tile_center(Vector2i(int(args[i + 2]), int(args[i + 3])))
	player.rotation.y = deg_to_rad(float(args[i + 4]))
	if args.size() > i + 5:
		player.head.rotation.x = deg_to_rad(float(args[i + 5]))  # pitch
	if args.size() > i + 6 and args[i + 6] == "freeze":
		for p in get_tree().get_nodes_in_group("person"):
			p.set_process(false)
			p.rotation.y = PI
			if "unshaded" in args:
				for m in p.mats:
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if "opencurtains" in args:
		for c in get_tree().get_nodes_in_group("level")[0].get_node("Curtains").get_children():
			c.hold(10.0)
	for a in args:
		if a.begins_with("bright="):   # 설정 창의 화면 밝기 미리 보기
			GameState.brightness = float(a.substr(7))
			GameState.apply_settings()
	if "settings" in args:
		get_tree().get_first_node_in_group("hud").settings.open()
	if "manylights" in args:   # 빛이 많을 때 케미라이트가 묻히는지 확인: 랜턴 2개를 뒤쪽에 놓고 케미라이트 4개를 앞으로
		player.lanterns_held = 2
		player.rotation.y += PI
		player._place()
		player.rotation.y += 0.6
		player._place()
		player.rotation.y -= PI + 0.6
		player.chemlights = 5
		for a in [-0.45, -0.15, 0.15, 0.45]:
			player.rotation.y += a
			player.stamina = 100.0
			player._throw_chemlight()
			player.rotation.y -= a
	if "chem" in args:   # 앞쪽으로 케미라이트 두 개 던지기
		player._throw_chemlight()
		player.rotation.y += 0.25
		player._throw_chemlight()
		player.rotation.y -= 0.25
	if "crack" in args:   # 가장 가까운 문을 틈만 열기
		var best = null
		for d in get_tree().get_nodes_in_group("level")[0].get_node("Doors").get_children():
			if best == null or d.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
				best = d
		best.amount = 0.3
		best._apply()
	if "pocket" in args:   # 주머니 확인 (C를 누르고 있는 상태)
		Input.action_press("check_pocket")
	if "lampoff" in args:
		player.headlamp.on = false
	if "lantern" in args:   # 앞에 랜턴을 놓고 한 걸음 물러서서 찍기
		player._toggle_lantern()
		player.global_position += player.global_transform.basis.z * 0.9
	for a in args:
		if a.begins_with("dawn="):
			get_tree().get_first_node_in_group("night").set_progress(float(a.substr(5)))
		if a.begins_with("injury="):
			player.injury = float(a.substr(7))
		if a.begins_with("stamina="):
			player.stamina = float(a.substr(8))
			player.since_use = 0.0
			player.regen_delay = 99.0   # 찍는 동안 차지 않게
		if a.begins_with("bandages="):
			player.bandages = int(a.substr(9))
		if a.begins_with("battery="):
			player.headlamp.battery = float(a.substr(8))
		if a.begins_with("rescued="):   # 구한 사람이 홀에 모인 모습
			var ps := get_tree().get_nodes_in_group("person")
			for k in int(a.substr(8)):
				var pp = ps[k]
				pp._set_state(2)
				pp.waiting = true
				pp.wait_pos = level.take_wait_spot()
				pp.global_position = pp.wait_pos
				pp.tile = Vector2i(-100, -100)
				pp.set_process(true)
	for a in args:
		if a.begins_with("mad="):   # 가장 가까운 석상 하나를 광인으로 (값 = 풀린 정도 0~1)
			var best = null
			for pp in get_tree().get_nodes_in_group("person"):
				if best == null or pp.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
					best = pp
			best._set_state(1)
			best.sanity = float(a.substr(4))
			best.sanity_speed = 0.0
	for a in args:
		if a.begins_with("tip=") and level.has_node("Tutorial"):   # 튜토리얼 안내 자막과 키 표시
			level.get_node("Tutorial").preview(int(a.substr(4)))
	var stiff := -1.0
	for a in args:
		if a.begins_with("stiff="):
			stiff = float(a.substr(6))
	if "note" in args:
		var n = get_tree().get_nodes_in_group("note")[0] if get_tree().has_group("note") else null
		if n:
			n.interact(player)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < (9000 if "dawnend" in args else (6000 if "ending" in args else (4000 if ("chem" in args or "manylights" in args) else (2200 if ("intro" in args or stiff >= 0.0) else 700)))):
		if stiff >= 0.0:
			player.stiff = stiff
		if "grab" in args:
			player.grab_cooldown = 1.2
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT saved ", out)
	get_tree().quit()
