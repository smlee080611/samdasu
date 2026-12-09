extends Node
## 자동 점검: godot --headless --path . -- selftest
## 튜토리얼 점검만 빨리 돌리기: godot --headless --path . -- selftest only_tutorial

func _ready() -> void:
	_run.call_deferred()

var fails := 0

## 새 점검 항목은 ok/FAIL로 적는다 (끝에 실패 개수를 모아 보여 줌)
func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("TEST ", what, " ", "ok" if ok else "FAIL", "  ", detail)

func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _run() -> void:
	await _wait(5)
	var level: Level = get_tree().get_first_node_in_group("level")
	var player = get_tree().get_first_node_in_group("player")
	if "only_tutorial" in OS.get_cmdline_user_args():
		await _tutorial(level, player)
		print("SELFTEST 새 점검 실패 ", fails, "개")
		get_tree().quit()
		return
	await _supplies(level, player)
	var lobby_statue = level.get_node("Tutorial").get_node(level.get_node("Tutorial").statue)
	_check("lobby statue stays stone in the dark", lobby_statue.state == 0 and lobby_statue.body_t == 0.0 and level.to_tile(lobby_statue.global_position) == Vector2i(21, 14), "body_t=%.2f" % lobby_statue.body_t)
	var p = get_tree().get_nodes_in_group("person")[0]
	var stand: Vector2i = p.tile + Vector2i(0, 1)
	if not level.is_walkable(stand):
		stand = p.tile + Vector2i(1, 0)
	player.global_position = level.tile_center(stand)
	player.look_at(level.tile_center(p.tile), Vector3.UP)
	player.head.rotation.x = -0.15
	print("TEST person=", p.person_name, " tile=", p.tile, " player=", stand, " persons=", get_tree().get_nodes_in_group("person").size(), " curtains=", GameState.curtains_total)
	# 바른 순서: 석상이 아직 돌일 때 랜턴부터 놓고(무릎 꿇는 동안 안전), 헤드램프로 깨운다
	player._toggle_lantern()
	await _wait(240)
	print("TEST after light: state=", p.state, " body_t=", p.body_t, " sanity=", p.sanity)
	player.headlamp.on = false
	await _wait(700)             # 풀리는 데 약 10초
	print("TEST after lantern: state=", p.state, " stiff=", player.stiff)
	var door = get_tree().get_nodes_in_group("blocker").filter(func(b): return b.has_method("interact"))[0]
	door.interact(player)   # 닫힘 → 틈
	door.interact(player)   # 틈 → 활짝
	print("TEST door open=", door.open, " walkable=", level.is_walkable(level.to_tile(door.global_position)))
	door.interact(player)   # 활짝 → 닫힘
	print("TEST door open=", door.open)
	var c = get_node("/root/Main/Floors/Level1F/Curtains").get_child(0)
	c.hold(2.0)
	print("TEST curtain open=", c.open, " curtains_open=", GameState.curtains_open)
	var front := level.to_tile(c.global_position + c.global_transform.basis.z * 2.0)
	player.global_position = level.tile_center(front)
	player.look_at(Vector3(c.global_position.x, 0, c.global_position.z), Vector3.UP)
	player.head.rotation.x = 0
	await _wait(3)
	print("TEST ray sees curtain=", player.looking_at() == c)
	# 붙잡힘: 헤드램프가 잠깐 꺼지고 화면이 흔들림
	player.grab_cooldown = 0.0
	player.grabbed("x")
	print("TEST grab lamp_off=", not player.headlamp.is_on(), " shake=", player.shake)
	# 교대: 홀에서 기다리는 사람이 있으면 이어받기
	var heir = null
	for q in get_tree().get_nodes_in_group("person"):
		if q.state == 0:
			heir = q
			break
	# 직원이 아니면 이어받지 못한다 → 그때는 게임 끝
	heir._set_state(2)
	heir.waiting = true
	heir.person_name = "환자 시험"
	_check("patients cannot relay", get_tree().get_first_node_in_group("main").find_heir() == null, "")
	heir.person_name = "간호사 시험"
	_check("staff can relay", get_tree().get_first_node_in_group("main").find_heir() == heir and get_tree().get_first_node_in_group("main").staff_waiting() == 1, "")
	heir.tile = Vector2i(-100, -100)
	heir.global_position = Vector3(6.6, 0, 16.5)
	GameState.rescued = 1
	var n_before := get_tree().get_nodes_in_group("person").size()
	player.global_position = level.tile_center(Vector2i(16, 6))
	player.stiff = 100.0
	await _wait(10)
	print("TEST relay: game_over=", GameState.game_over, " stiff=", player.stiff, " player=", level.to_tile(player.global_position), " rescued=", GameState.rescued, " persons ", n_before, "->", get_tree().get_nodes_in_group("person").size())
	var me = get_tree().get_nodes_in_group("person").filter(func(q): return q.person_name == "간호사 (나)")
	await _wait(5)
	print("TEST relay heir items baton=", player.has_baton, " chem=", player.chemlights, " dropped_baton=", get_tree().get_root().find_children("*", "Area3D", true, false).filter(func(n): return n.get_script() and n.get_script().resource_path.ends_with("baton_pickup.gd")).size())
	player.set_baton(true)
	print("TEST relay statue at=", me[0].tile if me.size() > 0 else "none", " state=", me[0].state if me.size() > 0 else -1)
	await _wait(400)
	print("TEST after relay ui_blocking=", GameState.ui_blocking)
	var ev = get_node("/root/Main/Floors/Level1F/Events")
	ev.door_t = 0.0
	player.global_position = level.tile_center(Vector2i(18, 3))
	player.rotation.y = 0.0
	await _wait(5)
	print("TEST door event closed=", ev.doors_done)
	player.global_position = level.tile_center(Vector2i(19, 9))
	await _wait(200)
	print("TEST station event=", ev.station_done)
	GameState.rescued = 1
	player.global_position = level.tile_center(Vector2i(18, 3))
	await _wait(5)
	print("TEST elevator event=", ev.elevator_done)
	# 랜턴: 놓는 데 시간이 걸리고 천천히 밝아짐
	player.global_position = level.tile_center(Vector2i(16, 12))
	GameState.game_over = false
	player.stiff = 0.0
	player.lanterns_held = 1
	player._toggle_lantern()
	await _wait(20)
	print("TEST kneel placing lanterns_held=", player.lanterns_held, " kneel=", snapped(player.kneel_t, 0.01))
	await _wait(40)
	var lt = player.placed_lanterns[-1]
	print("TEST lantern placed lit_k=", snapped(lt.lit_k, 0.01), " power=", snapped(lt.light.power, 0.01))
	await _wait(160)
	print("TEST lantern later lit_k=", snapped(lt.lit_k, 0.01))
	# 광인이 걸어가는 사람을 붙잡음
	player.global_position = level.tile_center(Vector2i(18, 3))
	player.headlamp.on = false
	var ps = get_tree().get_nodes_in_group("person").filter(func(q): return q.state == 0)
	var walker = ps[0]
	var mad = ps[1]
	walker.global_position = level.tile_center(Vector2i(28, 12)); walker.tile = Vector2i(28, 12); walker.target = walker.tile
	walker._set_state(2)
	mad.global_position = level.tile_center(Vector2i(26, 12)); mad.tile = Vector2i(26, 12); mad.target = mad.tile
	mad._set_state(1); mad.sanity = 0.3; mad.sanity_speed = 0.0
	await _wait(240)
	print("TEST npc grab held_t=", snapped(walker.held_t, 0.1), " held=", walker.held_by == mad, " victim=", mad.victim == walker)
	await _wait(300)
	print("TEST npc after 9s state=", walker.state)
	# 회복한 사람이 현관 밖 마당으로 나가 기다림
	var ps2 = get_tree().get_nodes_in_group("person").filter(func(q): return q.state == 0)
	var w2 = ps2[0]
	var before := GameState.rescued
	player.global_position = level.tile_center(Vector2i(28, 6))
	player.headlamp.on = true
	w2.global_position = level.tile_center(Vector2i(2, 12)); w2.tile = Vector2i(2, 12); w2.target = w2.tile
	w2._set_state(2)
	w2.confusion = 0.0
	await _wait(2400)
	# 달리기: 스태미나가 닳고, 다 떨어지면 못 달림
	player.global_position = level.tile_center(Vector2i(5, 12))
	player.rotation.y = -PI * 0.5
	Input.action_press("sprint"); Input.action_press("move_forward")
	await _wait(120)
	print("TEST sprint sprinting=", player.sprinting, " stamina=", snapped(player.stamina, 1))
	await _wait(240)
	print("TEST sprint after 6s stamina=", snapped(player.stamina, 1), " winded=", player.winded, " sprinting=", player.sprinting)
	Input.action_release("sprint"); Input.action_release("move_forward")
	var all_out := true
	for k in 20:
		if not level.is_outdoor(level.to_tile(level.take_wait_spot())):
			all_out = false
	# 케미라이트: 던지면 하나 줄고 바닥에 떨어져 빛남, 손에 있으면 붙잡힘을 막음
	player.global_position = level.tile_center(Vector2i(10, 6))
	player.rotation.y = -PI * 0.5
	player.chemlights = 2
	player.stamina = 100.0   # 앞 달리기 점검에서 바닥난 채라 던지기(스태미나 5)가 안 됨
	var before_nodes := get_tree().get_nodes_in_group("light_source").size()
	player._throw_chemlight()
	await _wait(150)
	var cl = get_tree().get_nodes_in_group("light_source").size() - before_nodes
	print("TEST chem thrown left=", player.chemlights, " new lights=", cl)
	var sticks = get_tree().get_root().find_children("*", "Node3D", true, false).filter(func(n): return n.get_script() and n.get_script().resource_path.ends_with("chemlight.gd"))
	var st0 = sticks[-1]
	print("TEST chem landed flying=", st0.flying, " y=", snapped(st0.global_position.y, 0.01), " dist=", snapped(Vector2(st0.global_position.x, st0.global_position.z).distance_to(Vector2(player.global_position.x, player.global_position.z)), 0.1), " bounces=", st0.bounces)
	# 경광봉: 앞의 광인을 휘두르기로 물러나게, 밀치기로 밀어냄
	var ps3 = get_tree().get_nodes_in_group("person").filter(func(q): return q.state == 0)
	var m3 = ps3[0]
	player.global_position = level.tile_center(Vector2i(16, 6))
	player.rotation.y = -PI * 0.5
	player.stamina = 100.0
	m3.global_position = player.global_position + Vector3(1.2, 0, 0); m3.tile = level.to_tile(m3.global_position); m3.target = m3.tile
	m3._set_state(1); m3.sanity = 0.3; m3.sanity_speed = 0.0
	player.baton_cd = 0.0
	player._baton_attack(1)
	print("TEST baton swing retreat=", snapped(m3.retreat_t, 0.1), " stamina=", snapped(player.stamina, 1))
	await _wait(60)
	m3.global_position = player.global_position + Vector3(1.2, 0, 0); m3.tile = level.to_tile(m3.global_position); m3.target = m3.tile
	player.baton_cd = 0.0
	var p_before: Vector3 = m3.global_position
	player._baton_attack(2)
	print("TEST baton shove pushed=", snapped(m3.global_position.distance_to(p_before), 0.1), " retreat=", snapped(m3.retreat_t, 0.1))
	print("TEST red light neutral lit=", LightSystem.is_lit(m3.global_position, [m3.get_rid()]), " in_neutral=", LightSystem.in_neutral(m3.global_position, [m3.get_rid(), player.get_rid()]))
	# 경광봉 너프: 스태미나 소모가 예전(10, 30)의 2배 이상, 휘두른 뒤 약 1초 무방비(이동·시점 둔화, 재사용 불가)
	_check("baton cost x2+", player.swing_stamina >= 20.0 and player.shove_stamina >= 60.0, "swing=%d shove=%d" % [player.swing_stamina, player.shove_stamina])
	_check("baton recover", player.recover_t >= 1.0 and player.baton_cd >= 1.0 and player.move_mult() < 0.5 and player.look_mult() < 0.5,
			"recover=%.2f cd=%.2f move=%.2f look=%.2f" % [player.recover_t, player.baton_cd, player.move_mult(), player.look_mult()])
	var st_before: float = player.stamina
	player._baton_attack(1)
	_check("baton no reuse during recover", player.stamina == st_before, "stamina %d->%d" % [st_before, player.stamina])
	await _wait(100)
	_check("baton recovered after ~1.5s", player.recover_t == 0.0 and player.move_mult() == 1.0, "recover=%.2f" % player.recover_t)
	# 문: E를 누를 때마다 살짝 열림(틈) → 활짝 → 닫힘. 틈이면 빛은 통과, 사람은 못 지나감
	var d2 = get_node("/root/Main/Floors/Level1F/Doors").get_children().filter(func(d): return d.amount < 0.05)[0]
	var dt2: Vector2i = level.to_tile(d2.global_position)
	d2.interact(player)
	await _wait(2)
	_check("door press 1 crack", d2.amount > 0.05 and d2.amount < 0.6 and not level.is_walkable(dt2) and (d2.collision_layer & 1) == 0,
			"amount=%.2f walkable=%s" % [d2.amount, level.is_walkable(dt2)])
	d2.interact(player)
	await _wait(2)
	_check("door press 2 open", d2.amount >= 0.98 and level.is_walkable(dt2), "amount=%.2f" % d2.amount)
	d2.interact(player)
	await _wait(2)
	_check("door press 3 close", d2.amount == 0.0 and not level.is_walkable(dt2) and (d2.collision_layer & 1) == 1, "amount=%.2f" % d2.amount)
	_check("door no hold", not d2.has_method("hold"))
	# 뒤지기
	var lockers = get_node("/root/Main/Floors/Level1F/Props").get_children().filter(func(q): return q.get("loot") == "battery")
	player.headlamp.battery = 20.0
	var lk = lockers[0]
	lk.hold(0.5); var done: bool = lk.hold(1.5)
	print("TEST search done=", done, " battery=", snapped(player.headlamp.battery, 1), " searched=", lk.searched)
	player.headlamp.adjust_zoom(1.0)
	await _wait(3)
	print("TEST zoom narrow angle=", snapped(player.headlamp.spot_angle, 0.1), " range=", snapped(player.headlamp.spot_range, 0.1))
	print("TEST 20 more wait spots all outdoors=", all_out)
	print("TEST exit: waiting=", w2.waiting, " rescued ", before, "->", GameState.rescued, " pos=", w2.global_position.snapped(Vector3(0.1, 0.1, 0.1)), " outdoor=", level.is_outdoor(level.to_tile(w2.global_position)))
	await _new_tests(level, player)
	print("SELFTEST 새 점검 실패 ", fails, "개")
	get_tree().quit()

func _new_tests(level: Level, player) -> void:
	GameState.game_over = false
	GameState.ui_blocking = false
	player.stiff = 0.0
	# 배터리 총량: 처음 100 + 홀 축전지 + 예비 배터리
	var packs = get_node("/root/Main/Floors/Level1F/Props").get_children().filter(func(q): return q.get("loot") == "battery" and not q.searched)
	var total: float = 100.0 + level.hall_reserve + (packs.size() + 1) * level.battery_amount   # +1: 위 점검에서 하나 뒤짐
	_check("battery budget", total <= 900.0 and packs.size() + 1 <= 7, "total=%d packs=%d hall=%d amount=%d" % [total, packs.size() + 1, level.hall_reserve, level.battery_amount])
	# 홀 충전은 축전지가 바닥나면 멈춘다
	level.hall_reserve = 5.0
	player.headlamp.on = false
	player.headlamp.battery = 50.0
	player.global_position = level.tile_center(level.entrance_tile)
	await _wait(90)
	_check("hall reserve limited", absf(player.headlamp.battery - 55.0) < 1.5 and level.hall_reserve == 0.0, "battery=%.1f reserve=%.1f" % [player.headlamp.battery, level.hall_reserve])
	# 석상을 풀 때 헤드램프 배터리가 크게 닳는다
	var stat = get_tree().get_nodes_in_group("person").filter(func(q): return q.state == 0 and not q.waiting)[0]
	var st_tile: Vector2i = stat.tile
	var stand: Vector2i = st_tile + Vector2i(0, 1)
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		if level.is_walkable(st_tile + d):
			stand = st_tile + d
			break
	player.global_position = level.tile_center(stand)
	player.look_at(level.tile_center(st_tile), Vector3.UP)
	player.head.rotation.x = -0.15
	player.headlamp.on = true
	player.headlamp.battery = 100.0
	await _wait(60)
	var drop: float = 100.0 - player.headlamp.battery
	_check("wake drains lamp", drop > 3.5, "1초에 %.1f 닳음 (평소 %.1f) body_t=%.2f" % [drop, player.headlamp.drain_per_sec, stat.body_t])
	stat._set_state(0); stat.body_t = 0.0
	player.headlamp.on = false
	await _stamina(level, player)
	await _floors(level, player)
	level = get_tree().get_first_node_in_group("level")
	await _basement(level, player)
	level = get_tree().get_first_node_in_group("level")
	await _tutorial(level, player)
	await _playtest_fixes(level, player)
	await _playtest_fixes2(level, player)
	# 하룻밤: 시계와 하늘. 시간은 HUD에 숫자로 안 나온다
	var night = get_tree().get_first_node_in_group("night")
	_check("night 35min (1F+2F+B1)", absf(night.night_seconds - 2100.0) < 1.0, "night=%ds" % night.night_seconds)
	night.set_progress(0.5)
	await _wait(2)
	var clocks = get_node("/root/Main/Floors/Level1F/Clocks").get_children()
	var want_min: float = -TAU * fmod(GameState.clock_minutes, 60.0) / 60.0
	_check("wall clocks", clocks.size() == 2 and absf(clocks[0].minute_hand.rotation.z - want_min) < 0.01, "count=%d time=%d:%02d" % [clocks.size(), int(GameState.clock_minutes) / 60, int(GameState.clock_minutes) % 60])
	var sky_half: float = night.sky_mat.get_shader_parameter("dawn")
	night.set_progress(0.9)
	await _wait(2)
	var sky_late: float = night.sky_mat.get_shader_parameter("dawn")
	_check("sky brightens", sky_half > 0.0 and sky_late > sky_half * 2.0, "dawn %.2f -> %.2f" % [sky_half, sky_late])
	var hud = get_node("/root/Main/HUD")
	var clock_txt := "%d:%02d" % [int(GameState.clock_minutes) / 60, int(GameState.clock_minutes) % 60]
	_check("no time on HUD", not (hud.center.text + hud.subtitle.text + hud.hint.text).contains(clock_txt))
	# 해돋이: 차광막을 걷은 방의 석상은 깨어나고, 닫힌 방의 석상은 그대로. 결과 화면
	var c = get_node("/root/Main/Floors/Level1F/Curtains").get_child(0)
	var room: Array[Vector2i] = c.room_tiles()
	_check("sunlit room tiles", room.size() >= 6 and room.size() <= 30, "tiles=%d" % room.size())
	var statues = get_tree().get_nodes_in_group("person").filter(func(q): return q.state == 0 and not q.waiting)
	var sun_p = statues[0]
	sun_p.global_position = level.tile_center(room[-1]); sun_p.tile = room[-1]; sun_p.target = sun_p.tile
	var dark_p = null
	for q in statues:
		if q != sun_p and not room.has(q.tile) and not level.is_outdoor(q.tile):
			var other_sun := false
			for c2 in get_tree().get_nodes_in_group("curtain"):
				if c2.open and c2.room_tiles().has(q.tile):
					other_sun = true
			if not other_sun:
				dark_p = q
				break
	var rescued_before := GameState.rescued
	night.set_progress(0.99999)
	await _wait(12)
	_check("sunrise", GameState.night_over and GameState.is_frozen(), "night_k=%.3f clock=%d" % [GameState.night_k, GameState.clock_minutes])
	_check("sunlit statue cured", sun_p.state == 2, "state=%d" % sun_p.state)
	_check("dark statue stays", dark_p != null and dark_p.state == 0, "state=%d" % (dark_p.state if dark_p else -1))
	await _wait(240)
	_check("result screen (newspaper)", hud.paper_mast.text == hud.paper_name and hud.paper_head.text.contains("%d명" % rescued_before) and hud.paper_body.text.contains("오전 5시 40분께") and hud.paper.get_meta("holder").modulate.a > 0.9,
			hud.paper_head.text + " / " + hud.paper_sub.text)
	print("TEST article: ", hud._result_text().replace("\n", " / "))


## 2층: 계단으로 오르내리기, 층마다 상태 보존, 수술등에 배터리 옮겨 꽂기, 구한 사람이 내려가기, 층을 건너는 교대
func _floors(level1: Level, player) -> void:
	var main = get_tree().get_first_node_in_group("main")
	var l2: Level = main.levels.get(2)
	_check("2F exists", l2 != null and not l2.is_inside_tree() and not l2.has_rest(), "")
	if l2 == null:
		return
	# 층 구조: main.tscn의 Floors 아래 층 씬들, 시작 층만 붙음. 출구는 계단에서 알아서 찾음
	_check("floors layout", main.floors_root.get_child_count() == 1 and main.floors_root.get_child(0) == level1 and main.levels.size() >= 2
			and l2.get_parent() == null, "floors=%d levels=%s" % [main.floors_root.get_child_count(), main.levels.keys()])
	_check("2F exits from stairs", l2.rescue_tile(Vector2i(30, 6)) == Vector2i(36, 4) and l2.rescue_tile(Vector2i(5, 6)) == Vector2i(2, 4),
			"%s %s" % [l2.rescue_tile(Vector2i(30, 6)), l2.rescue_tile(Vector2i(5, 6))])
	_check("stairs pairing", main.find_stairs(l2, "E", 1).arrive_tile == Vector2i(36, 4) and main.find_stairs(level1, "W", 2).arrive_tile == Vector2i(2, 4)
			and GameState.floor_label(-1) == "B1" and GameState.floor_label(2) == "2F", "")
	var p2 := 0
	var packs := 0
	for pr in l2.get_node("Props").get_children():
		if pr.get("loot") == "battery":
			packs += 1
	p2 = l2.get_node("People").get_child_count()
	_check("2F people/batteries", p2 >= 18 and p2 <= 24 and packs == 4 and l2.get_node("Lamps").get_child_count() == 4, "people=%d packs=%d" % [p2, packs])
	# 1층에 랜턴을 하나 놓고 올라간다 → 2층에선 안 보이고, 내려오면 그대로 있어야 한다
	var held_before: int = player.lanterns_held
	player.global_position = level1.tile_center(Vector2i(3, 6))
	player._place()
	var lan1: Node3D = player.placed_lanterns[-1]
	# 서쪽 계단 첫 단 앞으로 걸어 들어가기
	player.global_position = Vector3(4, 0, 6.45)
	player.rotation = Vector3.ZERO
	await _wait(100)
	var here = get_tree().get_first_node_in_group("level")
	_check("stairs up to 2F", GameState.floor_no == 2 and here == l2 and not level1.is_inside_tree() and here.to_tile(player.global_position) == Vector2i(2, 4),
			"floor=%d tile=%s" % [GameState.floor_no, here.to_tile(player.global_position)])
	_check("only 2F people active", get_tree().get_nodes_in_group("person").size() == p2 and not lan1.is_inside_tree(), "persons=%d" % get_tree().get_nodes_in_group("person").size())
	_check("2F is dark", not LightSystem.is_lit(l2.tile_center(Vector2i(9, 15))) and not l2.is_outdoor(Vector2i(9, 15)), "")
	# 2층 홀은 쉴 곳이 아니다: 홀에 서 있어도 몸이 굳는다
	player.global_position = l2.tile_center(Vector2i(19, 3))
	player.stiff = 10.0
	player.headlamp.on = false
	await _wait(60)
	_check("2F hall no rest", player.stiff > 10.5, "stiff=%.1f" % player.stiff)
	# 중환자실 천장등: 배터리를 옮겨 꽂는다
	var lamp = l2.get_node("Lamps/천장등_중환자실1")
	player.headlamp.battery = 100.0
	var tsum := 0.0
	for i in 120:   # E를 2초 누르고 있기
		tsum += 1.0 / 60.0
		lamp.hold(tsum)
	lamp.release(tsum)
	_check("lamp fed from headlamp", absf(lamp.charge - 50.0) < 2.0 and absf(player.headlamp.battery - 50.0) < 2.0, "charge=%.1f battery=%.1f" % [lamp.charge, player.headlamp.battery])
	var icu_p = null
	for q in l2.get_node("People").get_children():
		if q.tile == Vector2i(9, 16):
			icu_p = q
	_check("lamp lights ICU", LightSystem.is_lit(l2.tile_center(Vector2i(10, 15))) and LightSystem.light_at(l2.tile_center(Vector2i(13, 15)), [], true) > 0.25
			and not LightSystem.is_lit(l2.tile_center(Vector2i(10, 6))), "")
	# 등 아래에 서 있으면 몸이 풀린다
	player.global_position = l2.tile_center(Vector2i(10, 15))
	player.stiff = 40.0
	await _wait(60)
	_check("lamp protects body", player.stiff < 40.0, "stiff=%.1f" % player.stiff)
	_check("lamp wakes statue", icu_p != null and (icu_p.state != 0 or icu_p.body_t > 0.0), "state=%d body_t=%.2f" % [icu_p.state if icu_p else -1, icu_p.body_t if icu_p else -1.0])
	var c0: float = lamp.charge
	await _wait(60)
	_check("lamp drains", absf((c0 - lamp.charge) - lamp.drain_per_sec) < 0.3, "1초에 %.2f" % (c0 - lamp.charge))
	_check("headlamp not drained by lamp cure", player.headlamp.battery > 48.0, "battery=%.1f" % player.headlamp.battery)
	# 핵심 기믹: 등을 켜고 문을 닫아 두면, 깨어난 광인이 빛 밖으로 못 달아나 결국 정신이 돌아온다
	var icu := []
	for q in l2.get_node("People").get_children():
		if q.tile.x >= 5 and q.tile.x <= 15 and q.tile.y >= 14:
			icu.append(q)
	var icu_door = null
	for d in l2.get_node("Doors").get_children():
		if l2.to_tile(d.global_position) == Vector2i(10, 13):
			icu_door = d
	_check("ICU door starts closed", icu_door != null and not icu_door.open, "")
	player.global_position = l2.tile_center(Vector2i(22, 12))   # 문 밖 멀리
	lamp.charge = 100.0
	await _wait(1200)
	var cured_n := 0
	for q in icu:
		if not is_instance_valid(q) or q.state == 2:
			cured_n += 1
	_check("lamp + closed door cures room", cured_n >= icu.size() - 1, "%d/%d 회복, 등 남은 양 %.0f" % [cured_n, icu.size(), lamp.charge])
	lamp.charge = 0.0
	# 정신이 돌아온 사람은 가까운 계단으로 내려간다 → 1층에 나타남
	var walker = null
	for q in l2.get_node("People").get_children():
		if q.tile == Vector2i(6, 9):
			walker = q
	walker.global_position = l2.tile_center(Vector2i(2, 6))
	walker.tile = Vector2i(2, 6); walker.target = walker.tile
	walker.confusion = 0.0
	walker._set_state(2)
	player.global_position = l2.tile_center(Vector2i(30, 12))   # 멀리 (따라오지 않게)
	var name_w: String = walker.person_name
	await _wait(300)
	var came = null
	for q in level1.get_node("People").get_children():
		if q.get("came_down") and q.person_name == name_w:
			came = q
	_check("cured go downstairs", not is_instance_valid(walker) and came != null and came.state == 2, "came=%s" % came)
	# 2층에 랜턴 하나 두고 내려간다
	player._place()
	var lan2: Node3D = player.placed_lanterns[-1]
	player.global_position = Vector3(4, 0, 6.45)
	await _wait(100)
	_check("stairs down to 1F", GameState.floor_no == 1 and level1.is_inside_tree() and not l2.is_inside_tree() and lan1.is_inside_tree() and not lan2.is_inside_tree(),
			"floor=%d" % GameState.floor_no)
	player.global_position = level1.tile_center(Vector2i(19, 12))   # 옆에 있으면 따라오려고 기다리니 비켜 준다
	await _wait(240)
	_check("came-down walks out", came.tile != Vector2i(2, 4) or came.waiting, "tile=%s waiting=%s" % [came.tile, came.waiting])
	player._pick_up(lan1)
	# 다시 올라가 랜턴이 그대로 있는지
	player.global_position = Vector3(72, 0, 6.45)
	await _wait(100)
	_check("2F state kept", GameState.floor_no == 2 and lan2.is_inside_tree() and player.global_position.distance_to(l2.tile_center(Vector2i(36, 4))) < 0.5, "pos=%s" % player.global_position)
	player.global_position = lan2.global_position + Vector3(0.5, 0, 0)
	player._pick_up(lan2)
	_check("lanterns back", player.lanterns_held == held_before, "held=%d before=%d" % [player.lanterns_held, held_before])
	# 2층에서 완전히 굳으면 1층 마당에서 기다리던 사람이 이어받는다
	var heir = main.find_heir()
	if heir == null:
		var w = level1.get_node("People").get_child(0)
		w.waiting = true
		w.person_name = "간호사 시험둘"
		heir = w
	var n2 := l2.get_node("People").get_child_count()
	player.global_position = l2.tile_center(Vector2i(30, 6))
	player.headlamp.on = false
	player.stiff = 99.9
	await _wait(30)
	_check("relay across floors", GameState.floor_no == 1 and level1.is_inside_tree() and l2.get_node("People").get_child_count() == n2 + 1 and player.stiff < 1.0,
			"floor=%d people2=%d->%d" % [GameState.floor_no, n2, l2.get_node("People").get_child_count()])
	await _wait(240)   # 교대 안내 화면
	GameState.ui_blocking = false
	player.headlamp.on = false
	# 현관 로비까지 온 사람은 플레이어가 바로 옆에 있어도 따라오지 않고 알아서 나간다 (바로 구출로 셈)
	var lob = null
	for q in level1.get_node("People").get_children():
		if q.state == 0 and not q.waiting:
			lob = q
			break
	lob.global_position = level1.tile_center(Vector2i(19, 15))
	lob.tile = Vector2i(19, 15); lob.target = lob.tile
	lob._set_state(2)
	player.global_position = level1.tile_center(Vector2i(19, 14))   # 바로 옆 (예전엔 여기서 멈춰 기다렸음)
	var r0 := GameState.rescued
	await _wait(30)
	_check("lobby auto exit counts", lob.leaving and GameState.rescued == r0 + 1, "leaving=%s rescued %d->%d" % [lob.leaving, r0, GameState.rescued])
	await _wait(420)
	_check("lobby auto exit walks out", lob.waiting and GameState.rescued == r0 + 1, "tile=%s waiting=%s rescued=%d" % [lob.tile, lob.waiting, GameState.rescued])


## PEAK식 스태미나: 막대 하나, 굳음·부상이 최대치를 깎음, 쓰고 나서 잠깐 뒤에 회복, 굳으면 랜턴 못 놓음, 붕대
func _stamina(level: Level, player) -> void:
	player.global_position = level.tile_center(Vector2i(28, 12))
	player.headlamp.on = true
	player.stiff = 50.0
	player.injury = 20.0
	await _wait(2)
	_check("max stamina cut by stiff+injury", absf(player.max_stamina() - 50.0) < 1.5 and player.stamina <= player.max_stamina() + 0.01,
			"max=%.1f stamina=%.1f" % [player.max_stamina(), player.stamina])
	_check("bar shows cuts", absf(get_node("/root/Main/HUD").stamina_bar.injury - 20.0) < 0.5 and get_node("/root/Main/HUD").stamina_bar.stiff_part > 25.0, "")
	# 굳음 50 이상이면 랜턴을 못 놓는다 (손에 랜턴이 있고, 근처에 놓아 둔 랜턴이 없는 자리에서)
	var held_before_test: int = player.lanterns_held
	player.lanterns_held = 2
	player.global_position = level.tile_center(Vector2i(30, 6))
	var held: int = player.lanterns_held
	player._toggle_lantern()
	_check("lantern locked by stiffness", player.kneel_t == 0.0 and player.lanterns_held == held, "kneel=%.2f" % player.kneel_t)
	player.stiff = 0.0
	player.injury = 0.0
	player.stamina = 100.0
	# 랜턴 놓기는 스태미나 10, 쓴 직후 잠깐은 안 참
	player._toggle_lantern()
	var after: float = player.stamina
	_check("lantern costs stamina", absf(after - (100.0 - player.lantern_stamina)) < 0.5 and player.kneel_t > 0.0, "stamina=%.1f" % after)
	await _wait(30)
	_check("regen waits", player.stamina <= after + 0.5, "0.5초 뒤 %.1f" % player.stamina)
	await _wait(80)
	_check("regen waits 2s", player.stamina <= after + 0.5, "1.8초 뒤 %.1f" % player.stamina)
	await _wait(60)
	_check("regen after delay", player.stamina > after + 3.0, "2.8초 뒤 %.1f" % player.stamina)
	await _wait(30)
	var mine = player.placed_lanterns[-1]
	player.placed_lanterns.erase(mine)
	mine.queue_free()
	player.lanterns_held = held_before_test
	# 붙잡히면 부상, 붕대로 회복 (C 길게)
	player.grab_cooldown = 0.0
	player.grabbed("광인")
	_check("grab injures", player.injury >= player.grab_injury - 0.1, "injury=%.1f stiff=%.1f" % [player.injury, player.stiff])
	player.injury = 50.0
	player.bandages = 1
	Input.action_press("check_pocket")
	await _wait(int(player.bandage_seconds * 60) + 10)
	Input.action_release("check_pocket")
	_check("bandage heals", absf(player.injury - (50.0 - player.bandage_heal)) < 0.5 and player.bandages == 0, "injury=%.1f bandages=%d" % [player.injury, player.bandages])
	player.injury = 100.0
	_check("incapacitated by injury", player.incapacitated(), "")
	player.injury = 70.0; player.stiff = 60.0
	_check("incapacitated by both", player.incapacitated() and player.max_stamina() == 0.0, "max=%.1f" % player.max_stamina())
	player.injury = 0.0; player.stiff = 0.0; player.stamina = 100.0; player.grab_cooldown = 0.0
	# 뒤져서 붕대 찾기
	var bp = null
	for q in level.get_node("Props").get_children():
		if q.get("loot") == "bandage" and not q.searched:
			bp = q
			break
	var b0: int = player.bandages
	if bp:
		bp.hold(0.5); bp.hold(2.0)
	_check("bandage loot", bp != null and player.bandages == b0 + 1, "")
	player.headlamp.on = false


## 11/18 회의: 보급품은 홀 선반에서 챙김, 직원이 열쇠를 줌, 잠긴 방, 불 끄고 지나가면 석상이 붙잡음
func _supplies(level: Level, player) -> void:
	_check("starts empty-handed", player.lanterns_held == 0 and player.chemlights == 0 and player.bandages == 0 and not player.has_baton and player.keys == 0, "")
	var shelf = level.get_node("보급선반")
	_check("shelf near start (yard)", shelf.global_position.distance_to(player.global_position) < 9.0 and level.is_outdoor(level.to_tile(player.global_position)) and shelf.get_hint() != "", "거리 %.1f" % shelf.global_position.distance_to(player.global_position))
	shelf.interact(player)
	_check("take what you can carry", player.lanterns_held == player.max_lanterns and player.chemlights == player.max_chemlights and player.bandages == player.max_bandages and player.has_baton
			and shelf.lanterns == 1 and shelf.chemlights == 5 and shelf.bandages == 0, "남은 것: 랜턴 %d 케미 %d 붕대 %d" % [shelf.lanterns, shelf.chemlights, shelf.bandages])
	await _wait(30)
	_check("items shown above bar", get_node("/root/Main/HUD").stamina_bar.items_text.contains("랜턴 2") and get_node("/root/Main/HUD").stamina_bar.items_text.contains("붕대 2"), get_node("/root/Main/HUD").stamina_bar.items_text)
	# 직원 수와 보상
	var staff := 0
	var keygivers := 0
	for q in level.get_node("People").get_children():
		if q.is_staff():
			staff += 1
		if q.gift == "key":
			keygivers += 1
	_check("1F staff", staff >= 5 and keygivers >= 2, "직원 %d 열쇠 줄 사람 %d" % [staff, keygivers])
	# 잠긴 방: 열쇠 없이는 안 열리고, 구한 직원이 열쇠를 건네면 열린다
	var locked_door = null
	for d in level.get_node("Doors").get_children():
		if d.locked:
			locked_door = d
			break
	locked_door.interact(player)
	_check("locked without key", locked_door.locked and locked_door.amount < 0.05, "")
	locked_door.interact(null)   # 공포 사건 같은 스크립트로도 안 열림
	_check("locked for scripts", locked_door.locked and locked_door.amount < 0.05, "")
	var nurse = null
	for q in level.get_node("People").get_children():
		if q.gift == "key":
			nurse = q
			break
	var home: Vector3 = player.global_position
	player.global_position = nurse.global_position + Vector3(1.5, 0, 0)
	await _wait(3)
	_check("statue gives nothing", player.keys == 0, "")
	nurse._set_state(2)
	await _wait(3)
	_check("cured staff gives key", player.keys == 1 and nurse.gift == "", "keys=%d" % player.keys)
	nurse._set_state(0)
	nurse.body_t = 0.0
	nurse.gift = "key"
	locked_door.interact(player)
	_check("key unlocks", not locked_door.locked and locked_door.amount > 0.05, "amount=%.2f" % locked_door.amount)
	locked_door.amount = 0.0
	locked_door._apply()
	locked_door.locked = true
	# 불을 끄고 석상 옆을 지나가면 붙잡힌다. 불을 켜면 놓는다
	var st = null
	for q in level.get_node("People").get_children():
		if q.state == 0 and q != nurse and level.tile_center(q.tile).distance_to(level.tile_center(Vector2i(19, 3))) > 12.0:
			st = q
			break
	var grabbers := 0
	for q in level.get_node("People").get_children():
		if q.grabber == 1:
			grabbers += 1
	_check("some statues grab", grabbers >= 3 and grabbers <= 14, "붙잡는 석상 %d / %d" % [grabbers, level.get_node("People").get_child_count()])
	st.grabber = 1
	st.grab_rest_t = 0.0
	player.headlamp.on = true
	player.global_position = st.global_position + Vector3(1.0, 0, 0)
	player.look_at(st.global_position + Vector3(5, 0, 0), Vector3.UP)   # 등지고 서서 석상을 비추지 않게
	player.grab_cooldown = 0.0
	await _wait(10)
	_check("lamp on: no grab", player.held_by_statue == null, "")
	player.headlamp.on = false
	st.body_t = 0.0
	await _wait(10)
	var s0: float = player.stiff
	var i0: float = player.injury
	_check("lamp off: statue grabs", player.held_by_statue == st, "")
	await _wait(60)
	_check("held: stiff and injury rise, cannot move", player.stiff > s0 + 4.0 and player.injury > i0 + 2.0 and player.velocity.length() < 0.01, "stiff +%.1f injury +%.1f" % [player.stiff - s0, player.injury - i0])
	var held_l: int = player.lanterns_held
	player._toggle_lantern()
	_check("held: cannot place lantern", player.kneel_t == 0.0 and player.lanterns_held == held_l, "")
	player.headlamp.on = true
	await _wait(5)
	_check("lamp on releases", player.held_by_statue == null and st.grab_rest_t > 0.0, "")
	# 나머지 점검은 예전 조건으로: 석상이 붙잡지 않게 하고, 상태를 되돌린다
	for lv in get_tree().get_first_node_in_group("main").all_levels():
		lv.statue_grab_ratio = 0.0
		for q in lv.get_node("People").get_children():
			q.grabber = 0
	st.body_t = 0.0
	st._random_statue_pose()
	player.headlamp.on = true
	player.headlamp.battery = 100.0
	player.stiff = 0.0
	player.injury = 0.0
	player.keys = 0
	player.bandages = 1
	player.global_position = home


## 지하 1층: 기계실 계단, 잠긴 발전기실, 셋이 돌리는 크랭크, 껌뻑이는 전구에 깨어나는 석상, 층별 차단기, 엔딩 기사
func _basement(level1: Level, player) -> void:
	var main = get_tree().get_first_node_in_group("main")
	var hud = get_node("/root/Main/HUD")
	var b1: Level = main.levels.get(-1)
	_check("B1 exists", b1 != null and not b1.is_inside_tree() and not b1.has_rest() and b1.exit_floor == 1, "")
	if b1 == null:
		return
	var gen = b1.get_node("Machines/발전기")
	_check("B1 contents", b1.get_node("People").get_child_count() == 12 and b1.get_node("Flickers").get_child_count() >= 8
			and gen.crank_tiles.size() == 3 and b1.get_node("Machines").get_child_count() == 4, "people=%d" % b1.get_node("People").get_child_count())
	# 1층 기계실 계단(옛 상담실)으로 내려간다
	_check("1F basement stair room", not level1.is_walkable(Vector2i(28, 9)) and level1.is_walkable(Vector2i(28, 8)) and level1.rows[9][28] == "v", "")
	player.headlamp.on = true
	player.global_position = Vector3(58, 0, 17.6)
	await _wait(100)
	_check("stairs down to B1", GameState.floor_no == -1 and b1.is_inside_tree() and b1.to_tile(player.global_position) == Vector2i(2, 4)
			and GameState.floor_label(GameState.floor_no) == "B1", "floor=%d tile=%s" % [GameState.floor_no, b1.to_tile(player.global_position)])
	for q in b1.get_node("People").get_children():   # 이 점검에서는 석상이 붙잡지 않게
		q.grabber = 0
	_check("B1 dark", not LightSystem.is_lit(b1.tile_center(Vector2i(15, 6)) + Vector3(0.6, 0, 0)), "")
	# 발전기실은 잠겨 있다
	var gdoor = null
	for d in b1.get_node("Doors").get_children():
		if b1.to_tile(d.global_position) == Vector2i(13, 7):
			gdoor = d
	player.keys = 0
	gdoor.interact(player)
	_check("generator room locked", gdoor.locked, "")
	player.keys = 1
	gdoor.interact(player)   # 열쇠로 열림 (틈)
	gdoor.interact(player)   # 활짝
	await _wait(60)
	b1.refresh_nav()
	_check("generator room opens with key", not gdoor.locked and b1.is_walkable(Vector2i(13, 7)), "amount=%.2f" % gdoor.amount)
	# 마당에 구해 둔 사람이 없으면 혼자서는 안 돌아간다
	for q in level1.get_node("People").get_children():
		q.waiting = false
	player.global_position = b1.tile_center(Vector2i(11, 11))
	gen.hold(0.1)
	await _wait(30)
	_check("alone: no crank", gen.crankers() <= 1 and not gen.cranking and gen.progress == 0.0, "crankers=%d" % gen.crankers())
	# 마당에 네 명(환자 셋, 간호사 하나)이 있으면: 환자 셋이 내려오고 직원은 교대용으로 남는다
	var yard := []
	for q in level1.get_node("People").get_children():
		if q.state == 0 and yard.size() < 4:
			q.state = 2
			q.waiting = true
			q.person_name = ("간호사 마당" if yard.size() == 0 else "환자 마당%d" % yard.size())
			yard.append(q)
	var rescued0: int = GameState.rescued
	gen._recall_t = 0.0
	gen.hold(0.2)
	await _wait(5)
	var helpers: Array = gen._helpers()
	_check("helpers come down", helpers.size() == 3 and main.staff_waiting() == 1 and GameState.rescued == rescued0, "helpers=%d staff_left=%d" % [helpers.size(), main.staff_waiting()])
	player.global_position = b1.tile_center(Vector2i(17, 9))   # 비켜서 지켜본다
	await _wait(1300)
	var at_post := 0
	for h in helpers:
		if is_instance_valid(h) and h.cranking:
			at_post += 1
	_check("helpers reach the crank", at_post == 3, "%d/3  %s" % [at_post, helpers.map(func(h): return h.tile if is_instance_valid(h) else Vector2i(-1, -1))])
	await _wait(240)
	_check("three people crank", gen.cranking and gen.progress > 0.02, "progress=%.3f" % gen.progress)
	# 돌리는 동안 전구가 껌뻑이고, 복도의 석상이 풀리기 시작한다
	var blink := false
	var thaw := 0.0
	var hall = null
	for q in b1.get_node("People").get_children():
		if q.tile == Vector2i(15, 6):
			hall = q
	for i in 600:
		await get_tree().physics_frame
		for f in b1.get_node("Flickers").get_children():
			if f.lit:
				blink = true
		if hall and is_instance_valid(hall):
			thaw = maxf(thaw, hall.body_t if hall.state == 0 else 1.0)
	_check("bulbs flicker while cranking", blink, "")
	_check("flicker thaws statues", thaw > 0.15, "복도 석상 풀린 정도 %.2f" % thaw)
	# 광인은 발전기 소리를 듣는다
	# (소리는 noise_every 1초마다 퍼진다. 방금 깨어난 광인은 아직 못 들었을 수 있으니 조금 기다려 준다)
	var heard := 0
	var mads := 0
	for i in 100:
		heard = 0
		for q in b1.get_node("People").get_children():
			if q.state == 1 and q.noise_t > 0.0:
				heard += 1
		mads = b1.get_node("People").get_children().filter(func(q): return q.state == 1).size()
		if heard == mads:
			break
		await get_tree().physics_frame
	_check("mads hear the generator", mads == 0 or heard == mads, "광인 %d 들은 수 %d" % [mads, heard])
	# 차단기는 발전기가 돌기 전에는 안 올라간다
	var br := {}
	for m in b1.get_node("Machines").get_children():
		if m.is_in_group("breaker"):
			br[m.floor_no] = m
	br[-1].interact(player)
	_check("breaker dead before start", not br[-1].on and not b1.powered, "")
	gen.progress = 0.999
	await _wait(30)
	_check("generator starts", gen.running and not gen.cranking, "progress=%.2f" % gen.progress)
	br[-1].interact(player)
	await _wait(5)
	_check("B1 breaker lights B1", br[-1].on and b1.powered and LightSystem.is_lit(b1.tile_center(Vector2i(20, 6)))
			and LightSystem.light_at(player.global_position, [player.get_rid()], true) > 0.25, "")
	br[1].interact(player)
	_check("one breaker at a time", not br[1].on and not level1.powered and gen.settle_t > 0.0, "settle=%.1f" % gen.settle_t)
	gen.settle_t = 0.0
	br[1].interact(player)
	_check("1F breaker", br[1].on and level1.powered and not main.all_powered(), "")
	# 엔딩 기사 (실제 엔딩은 게임을 멈추니 글만 확인하고 되돌린다)
	GameState.ending = "power"
	var keep := [GameState.dawn_cured, GameState.rescued]
	GameState.dawn_cured = 40
	var txt: String = hud._result_text()
	_check("power ending article", txt.contains(hud.paper_name) and txt.contains("발전기") and txt.contains("%d명도 깨어나" % 40), txt.replace("\n", " / ").left(200))
	# 교대 기록이 기사에 들어가는가
	GameState.fallen = [{"name": "", "clock": 222.0, "floor": 2}]
	var keep_name: String = GameState.player_name
	GameState.player_name = "간호사 송현아"
	txt = hud._result_text()
	_check("article names who fell inside", txt.contains("오전 3시 40분께 야간 근무 간호사 A씨") and txt.contains("2층 수술·중환자동에서 쓰러졌다") and txt.contains("뒤이어 들어갔고") and txt.contains("간호사 송현아 씨"), txt.replace("\n", " / ").right(260))
	GameState.fallen = []
	GameState.player_name = keep_name
	GameState.ending = "dawn"
	GameState.dawn_cured = keep[0]
	# 뒷정리: 불을 끄고 1층으로 올라간다 (뒤의 해돋이 점검이 정전 상태를 가정함)
	b1.power_off()
	level1.power_off()
	main._apply_env()
	for h in helpers:
		if is_instance_valid(h):
			h.queue_free()
	for q in b1.get_node("People").get_children():
		if q.state == 1:
			q._set_state(0)
	player.global_position = Vector3(4, 0, 6.45)
	await _wait(100)
	_check("stairs back up to 1F", GameState.floor_no == 1 and level1.is_inside_tree() and level1.to_tile(player.global_position) == Vector2i(27, 9), "floor=%d tile=%s" % [GameState.floor_no, level1.to_tile(player.global_position)])
	player.keys = 0
	player.stiff = 0.0
	player.injury = 0.0
	player.headlamp.on = false

## 튜토리얼 (tutorial.gd): 단계가 조건대로만 넘어가는지, 자리에 와야 뜨는지, 이미 한 행동은 건너뛰는지, 두 번째 판엔 안 나오는지
func _tutorial(level: Level, player) -> void:
	var tut = level.get_node("Tutorial")
	var st = tut.get_node(tut.statue)
	var shelf = level.get_node("보급선반")
	# 자동 점검은 "이미 본 판"으로 시작한다 (F9로 다시 시작한 판과 같은 길): 단계 안내가 꺼져 있어야 한다
	_check("tutorial not shown when already seen", GameState.tutorial_seen and not tut.active, "")
	# 깨끗한 상태로: 광인은 다시 석상으로(단계 11은 광인이 가까워도 뜨니까), 플레이어는 마당 시작 자리
	GameState.ui_blocking = false
	GameState.game_over = false
	for q in level.get_node("People").get_children():
		if q.state == 1:
			q._set_state(0)
	st._set_state(0)
	st.body_t = 0.0
	player.stiff = 0.0
	player.injury = 0.0
	player.stamina = 100.0
	player.since_use = 99.0
	player.headlamp.battery = 100.0
	player.headlamp.zoom = 0.4   # 처음 값 (앞 점검에서 끝까지 조여 놓았다)
	player.lanterns_held = 1
	player.chemlights = 3
	player.set_baton(true)
	shelf.lanterns = 1
	player.global_position = level.tile_center(Vector2i(19, 21))
	player.rotation = Vector3.ZERO
	var tips: Array = []
	var on_tip := func(keys: String, text: String, _s: float, _h: bool): tips.append([keys, text])
	GameState.tip.connect(on_tip)
	tut.start_delay = 0.0
	tut.line_gap = 0.0
	tut.message_wait = 0.0
	tut.remind_seconds = 1.0
	tut._next_free_ms = 0   # 앞 점검의 자막 때문에 기다리지 않게
	GameState.tutorial_seen = false
	tut.begin()
	await _wait(8)
	_check("tutorial begins: lamp off, lobby statue never grabs, marked seen", tut.active and not player.headlamp.on and st.grabber == 0 and GameState.tutorial_seen, "")
	# 1. 걷기. 키 이름은 입력 맵에서 읽는다. 가만히 있으면 1번 더 띄우고(한 번만), 시간이 지나도 넘어가지 않는다
	_check("step 1 tip, keys from input map", tips.size() == 1 and tips[0][0] == "WASD" and tut.index == 0, str(tips))
	await _wait(150)
	_check("reminded once, never advanced by time", tips.size() == 2 and tips[1][1] == tips[0][1] and tut.index == 0, "tips=%d index=%d" % [tips.size(), tut.index])
	for i in 25:
		player.global_position.x += 0.1
		await _wait(1)
	await _wait(3)
	_check("step 1 done by walking 2m", tut.index == 1, "index=%d" % tut.index)
	# 2. 선반 (마당, 선반 근처라 바로 뜬다)
	_check("step 2 tip near shelf", tips[-1][0] == "E" and tips[-1][1].contains("챙기자"), str(tips[-1]))
	shelf.interact(player)
	await _wait(5)
	_check("step 2 done by taking supplies", tut.index == 2, "index=%d" % tut.index)
	# 3. 헤드램프: 현관 문 앞에 가야 뜬다
	var n: int = tips.size()
	await _wait(40)
	_check("step 3 waits for its place", tips.size() == n and tut.index == 2, "tips %d→%d" % [n, tips.size()])
	player.global_position = level.tile_center(Vector2i(19, 19))
	await _wait(5)
	_check("step 3 tip at the door", tips.size() == n + 1 and tips[-1][0] == "F", str(tips[-1]))
	player.headlamp.toggle()
	await _wait(5)
	_check("step 3 done by lamp on", tut.index == 3 and player.headlamp.on, "index=%d" % tut.index)
	# 4. 휠: 한쪽만 돌려서는 안 넘어간다 (석상을 비추지 않게 남쪽을 보고)
	player.global_position = level.tile_center(Vector2i(19, 16))
	player.rotation.y = PI
	await _wait(5)
	player.headlamp.adjust_zoom(0.1)
	await _wait(5)
	var one_way: int = tut.index
	player.headlamp.adjust_zoom(-0.1)
	await _wait(5)
	_check("step 4 needs wheel both ways", tips[-2][0] == "마우스 휠" and one_way == 3 and tut.index == 4, "한쪽만=%d 양쪽=%d" % [one_way, tut.index])
	# 5. 로비 석상: 광인이 되는 순간 한 줄
	_check("step 5 tip by the lobby statue", tips[-1][1].contains("굳은 사람이 풀린다"), str(tips[-1]))
	player.headlamp.on = false   # 여기부터는 다른 석상을 깨우지 않게 끄고 다닌다
	st._set_state(1)
	await _wait(5)
	_check("step 5 done when statue turns mad, with a line", tut.index == 5 and tut.said.has("정신은 아직이다. 빛을 피해 도망친다."), "index=%d" % tut.index)
	st._set_state(0)
	st.body_t = 0.0
	# 6~7. 랜턴 놓기, 줍기 (광인이 됐다는 한 줄을 읽을 틈을 둔 뒤에 뜬다)
	await _wait(5)
	var too_soon: bool = tips[-1][0] == "Q"
	await _wait(70)
	_check("step 6 tip, after a pause", not too_soon and tips[-1][0] == "Q" and tips[-1][1].contains("내려놓으면"), str(tips[-1]))
	player.stiff = 0.0
	player._toggle_lantern()
	await _wait(70)
	_check("step 6 done by placing a lantern", tut.index == 6 and tips[-1][1].contains("다시 주울"), "index=%d %s" % [tut.index, str(tips[-1])])
	player._toggle_lantern()
	await _wait(60)
	_check("step 7 done by picking it up", tut.index == 7, "index=%d" % tut.index)
	# 8. 케미라이트: 남쪽 복도 입구
	player.global_position = level.tile_center(Vector2i(19, 12))
	player.stamina = 100.0
	await _wait(5)
	_check("step 8 tip at the corridor", tips[-1][0] == "G", str(tips[-1]))
	player._throw_chemlight()
	await _wait(5)
	_check("step 8 done by throwing", tut.index == 8, "index=%d" % tut.index)
	# 9. 달리기: 복도를 8m쯤 더 걸어야 뜬다
	n = tips.size()
	await _wait(20)
	var early: int = tips.size()
	for i in 60:
		player.global_position.x += 0.15
		await _wait(1)
	await _wait(5)
	_check("step 9 tip after walking on", early == n and tips.size() == n + 1 and tips[-1][0] == "Shift", "먼저 %d, 걸은 뒤 %d" % [early - n, tips.size() - n])
	player.stiff = 0.0
	player.stamina = 100.0
	player.rotation.y = PI * 0.5   # 서쪽(복도 방향)을 보고 달린다
	Input.action_press("sprint"); Input.action_press("move_forward")
	await _wait(150)
	Input.action_release("sprint"); Input.action_release("move_forward")
	_check("step 9 done by sprinting 2s", tut.index == 9, "index=%d sprint_t=%.1f" % [tut.index, tut._sprint_t])
	# 10. 막대 설명: 이 단계만 시간으로 (4초)
	await _wait(100)
	var mid: int = tut.index
	await _wait(170)
	_check("step 10 explains the bar, then 4s", mid == 9 and tut.index == 10 and tut.said.has("막대가 다 떨어지면 한동안 못 뛴다. 몸이 굳으면 막대도 짧아진다."), "2초=%d 4.5초=%d" % [mid, tut.index])
	# 11. 경광봉: 홀 근처(또는 광인이 가까울 때)
	player.global_position = level.tile_center(Vector2i(19, 6))
	player.stiff = 0.0
	player.stamina = 100.0
	player.since_use = 99.0
	await _wait(5)
	_check("step 11 tip", tips[-1][0] == "V · Space" and tips[-1][1].begins_with("[V]"), str(tips[-1]))
	player._baton_attack(1)
	await _wait(5)
	_check("step 11 done by swinging", tut.index == 11, "index=%d" % tut.index)
	# 12. 홀에서 쉬기
	player.global_position = level.tile_center(level.entrance_tile)
	await _wait(60)
	var resting: int = tut.index
	await _wait(140)
	_check("step 12 done by resting 3s in the hall", resting == 11 and tut.index == 12 and tut.said.has("여기는 비상 전원이 들어온다. 쉬면 몸이 풀리고 배터리가 찬다."), "1초=%d 3초=%d" % [resting, tut.index])
	# 13. 주머니 → 끝
	_check("step 13 tip", tips[-1][0] == "C", str(tips[-1]))
	Input.action_press("check_pocket")
	await _wait(5)
	Input.action_release("check_pocket")
	await _wait(5)
	_check("tutorial ends with the goal line", not tut.active and tips[-1][1] == tut.end_text, str(tips[-1]))
	# 두 번째 판: 씬을 다시 불러온 것처럼 새 튜토리얼 노드를 만들어도 시작하지 않는다
	var again := Node.new()
	again.set_script(load("res://scripts/objects/tutorial.gd"))
	level.add_child(again)
	await _wait(3)
	_check("second run: no tutorial", not again.active and GameState.tutorial_seen, "")
	again.queue_free()
	# 이미 해 본 행동은 건너뛴다: 차례가 오기 전에 헤드램프를 켰으면 현관 앞에서 "켜자"가 안 나온다
	shelf.lanterns = 1
	player.lanterns_held = 1
	player.global_position = level.tile_center(Vector2i(19, 21))
	GameState.tutorial_seen = false
	tut.begin()
	await _wait(5)
	player.headlamp.toggle()
	for i in 25:
		player.global_position.x += 0.1
		await _wait(1)
	shelf.interact(player)
	await _wait(5)
	player.global_position = level.tile_center(Vector2i(19, 19))
	await _wait(20)
	_check("skips a step already done", tut.index == 3 and not tut.said.has("안은 깜깜하다. 헤드램프를 켜자."), "index=%d said=%s" % [tut.index, str(tut.said)])
	tut.active = false
	GameState.clear_tip()
	# 처음 겪을 때만: 한 번만 나온다
	GameState.hints_seen.erase("locked_door")
	n = tips.size()
	GameState.first("locked_door")
	GameState.first("locked_door")
	await _wait(3)
	_check("first-time hint only once", tips.size() == n + 1 and tips[-1][1].begins_with("직원 열쇠가 있어야 한다"), "tips +%d" % (tips.size() - n))
	GameState.tip.disconnect(on_tip)
	# 뒤 점검을 위해 되돌린다
	player.headlamp.on = false
	player.stiff = 0.0
	player.injury = 0.0
	player.stamina = 100.0
	for l in player.placed_lanterns.duplicate():
		if is_instance_valid(l):
			player._pick_up(l)
	for q in level.get_node("People").get_children():
		if q.state == 1:
			q._set_state(0)

## 12/2 플테에서 나온 것: 문이 밖에서 안 닫힘, 빛이 많으면 케미라이트·랜턴 빛이 묻힘, 꽉 찼을 때 말없이 안 주워짐, 회복 시간·걸음 수치
func _playtest_fixes(level: Level, player) -> void:
	# 빛: 벽·바닥·천장이 구역별 메시로 나뉘고, 물체 하나에 비치는 빛 한도가 넉넉한가
	_check("level surfaces split by region", level.get_node("Surfaces").get_child_count() > 8 and int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) >= 16,
			"meshes=%d" % level.get_node("Surfaces").get_child_count())
	# 문: 근처에 사람이 없는, 잠기지 않은 문 하나를 고른다
	var door: Node3D = null
	for d in level.get_node("Doors").get_children():
		if d.locked:
			continue
		var near := false
		for q in level.get_node("People").get_children():
			if q.global_position.distance_to(d.global_position) < 4.5:
				near = true
		if not near:
			door = d
			break
	_check("found a free door", door != null, "")
	if door == null:
		return
	GameState.ui_blocking = false
	door.amount = 1.0
	door._apply()
	_check("open leaf can be aimed at", not door._leaf.disabled, "")
	for side in [1.0, -1.0]:
		# 문짝 면에서 0.8m: 문이 놓인 칸 안이지만 문틀에 걸리지는 않는 자리 (예전엔 여기서 안 닫혔다)
		door.amount = 1.0
		door._apply()
		player.global_position = door.to_global(Vector3(0, 0, 0.8 * side))
		door.interact(player)
		_check("door closes from 0.8m (side %+d)" % int(side), door.amount < door.CRACK and door._leaf.disabled, "amount=%.2f" % door.amount)
	door.amount = 1.0
	door._apply()
	player.global_position = door.to_global(Vector3(0, 0, 0.3))
	door.interact(player)
	_check("door stays open with the player in the frame", door.amount > 0.9, "amount=%.2f" % door.amount)
	# 문 칸으로 막 발을 떼던 사람은 닫히는 문 앞에서 제자리로 돌아선다
	var q = level.get_node("People").get_child(0)
	var keep := [q.tile, q.target, q.global_position]
	var dt: Vector2i = level.to_tile(door.global_position)
	var zdir: Vector3 = door.global_transform.basis.z
	var from: Vector2i = dt + Vector2i(roundi(zdir.x), roundi(zdir.z))
	q.tile = from
	q.global_position = level.tile_center(from)
	q.target = dt
	player.global_position = door.to_global(Vector3(0, 0, -1.6))
	door.interact(player)
	_check("door closes on someone still a step away, they turn back", door.amount < door.CRACK and q.target == from, "amount=%.2f target=%s" % [door.amount, str(q.target)])
	q.tile = keep[0]
	q.target = keep[1]
	q.global_position = keep[2]
	# 케미라이트 묶음: 꽉 찼으면 남아 있고, 자리가 나면 밟고 선 채로 주워진다
	var box: Node3D = load("res://scenes/chem_box.tscn").instantiate()
	box.amount = 3
	level.add_child(box)
	player.chemlights = player.max_chemlights
	_check("chem box stays when pockets are full", not box._take(player) and box.amount == 3, "")
	player.chemlights = player.max_chemlights - 2
	_check("chem box gives what fits", box._take(player) and box.amount == 1 and player.chemlights == player.max_chemlights, "amount=%d" % box.amount)
	box.queue_free()
	player._update_hand_stick()
	# 수치: 회복은 빨라졌지만 한 명에 드는 배터리는 예전(약 50)과 비슷해야 한다
	var fresh = load("res://scenes/person.tscn").instantiate()
	var lamp = player.headlamp
	var per_person: float = (lamp.drain_per_sec + lamp.wake_drain_per_sec) * (1.0 / fresh.sanity_speed + 1.0)
	_check("cure about 6s, battery per person unchanged (~50)", fresh.sanity_speed >= 0.15 and per_person > 45.0 and per_person < 60.0, "sanity %.2f, battery %.1f" % [fresh.sanity_speed, per_person])
	_check("cured people walk faster", fresh.walk_out_speed >= 2.2 and fresh.walk_out_speed < player.walk_speed, "%.1f" % fresh.walk_out_speed)
	fresh.free()

## 12/2 플테 두 번째 묶음: 계단 판정 범위, 바리케이드 칸, 2층 중앙 계단, 뒤지는 소리 겹침, 설정 창
func _playtest_fixes2(level: Level, player) -> void:
	var main = get_tree().get_first_node_in_group("main")
	var hud = get_tree().get_first_node_in_group("hud")
	GameState.ui_blocking = false
	# 바리케이드가 걸친 두 칸은 둘 다 길찾기에서 막힌다 (예전엔 (20,3)으로 광인이 걸어 들어갔다)
	_check("barricade blocks both tiles (1F)", not level.is_walkable(Vector2i(20, 3)) and not level.is_walkable(Vector2i(21, 3)) and level.is_walkable(Vector2i(19, 3)), "")
	# 계단: 계단실에 들어서기만 해서는(첫 단 1.2m 앞) 층이 안 바뀐다. 첫 단에 닿아야 바뀐다
	player.global_position = level.tile_center(Vector2i(2, 4))
	player.rotation = Vector3.ZERO
	await _wait(10)
	player.global_position = Vector3(4, 0, 7.2)
	await _wait(60)
	_check("stairs: standing in the stair room does not change floor", GameState.floor_no == 1, "floor=%d" % GameState.floor_no)
	player.global_position = Vector3(4, 0, 6.5)
	await _wait(100)
	var l2 = get_tree().get_first_node_in_group("level")
	_check("stairs: touching the first step does", GameState.floor_no == 2 and l2.floor_no == 2, "floor=%d" % GameState.floor_no)
	# 2층 중앙 계단: 올라가는 계단이 아니라 1층에서 올라오는 계단의 구멍 (막아 둠). 바리케이드 두 칸도 막힘
	_check("2F central stair is an opening down, barricaded", l2.rows[1][20] == "v" and l2.rows[2][21] == "v" and not l2.is_walkable(Vector2i(20, 3)) and not l2.is_walkable(Vector2i(21, 3))
			and l2.get_node("Props").find_child("stair_down_mid_1", false, false) != null, "")
	player.global_position = Vector3(4, 0, 6.5)
	await _wait(100)
	_check("back on 1F", GameState.floor_no == 1, "floor=%d" % GameState.floor_no)
	level = get_tree().get_first_node_in_group("level")
	# 뒤지는 소리: 손을 떼면 끊긴다 (끊어 눌러도 겹치지 않는다)
	var prop: Node = null
	for pr in level.get_node("Props").get_children():
		if pr.get("loot") != null and pr.loot != "" and not pr.searched:
			prop = pr
			break
	if prop:
		prop.hold(0.1)
		var snd: Node = prop._rummage
		var playing: bool = snd != null and is_instance_valid(snd)
		prop.release(0.1)
		await _wait(3)
		_check("rummage sound stops on release", playing and not is_instance_valid(snd) and not prop.searched, "")
		# 소리가 이미 끝나 지워진 뒤에 손을 떼도 멈추지 않는다 (12/9: Sfx.stop의 타입 오류)
		prop.hold(0.1)
		var snd2: Node = prop._rummage
		snd2.free()
		prop.release(0.1)
		Sfx.stop(snd2)
		_check("release after the sound already ended", not prop.searched, "")
	# 설정 창: 열면 게임이 멈추고, 값이 바로 적용되고, 닫으면 풀린다
	var keep := [GameState.volume, GameState.mouse_mult, GameState.brightness]
	hud.settings.open()
	_check("settings open pauses the game", hud.settings.visible and GameState.is_frozen(), "")
	hud.settings.sliders["mouse"].value = 2.0
	hud.settings.sliders["brightness"].value = 1.5
	hud.settings.sliders["volume"].value = 0.5
	var env: Environment = get_tree().get_first_node_in_group("world_env").environment
	_check("settings apply at once", is_equal_approx(GameState.mouse_mult, 2.0) and env.adjustment_enabled and is_equal_approx(env.adjustment_brightness, 1.5)
			and absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.5)) < 0.1, "mouse %.2f bright %.2f" % [GameState.mouse_mult, env.adjustment_brightness])
	hud.settings.sliders["volume"].value = keep[0]
	hud.settings.sliders["mouse"].value = keep[1]
	hud.settings.sliders["brightness"].value = keep[2]
	hud.settings.close()
	_check("settings close resumes", not hud.settings.visible and not GameState.ui_blocking and is_equal_approx(GameState.brightness, keep[2]), "")
