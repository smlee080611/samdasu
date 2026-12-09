extends Node
## 효과음. 어디서나 Sfx.play("click") 또는 Sfx.play_at("stone_crack", 위치)로 쓴다.
## 소리 파일은 res://sounds/ 에 있다. 파일을 같은 이름으로 바꿔 끼우면 그대로 적용된다.

var streams := {}

func _ready() -> void:
	for n in ["step_0", "step_1", "step_2", "stone_crack", "petrify", "mad_step_0", "mad_step_1",
			"grab", "door_open", "door_close", "curtain", "lantern", "click", "cured",
			"wheel_roll", "elevator_buzz", "inhale", "shriek", "snap", "toss", "whoosh", "thud", "rummage"]:
		streams[n] = load("res://sounds/%s.wav" % n)

## 3D 위치에서 나는 소리 (멀수록 작고, 좌우로 들림)
## 소리를 내는 노드를 돌려준다: 길게 누르다 손을 떼면 끊어야 하는 소리(뒤지기, 붕대 감기)는 받아 뒀다가 Sfx.stop()으로 끈다
func play_at(sound: String, pos: Vector3, volume_db := 0.0, pitch_jitter := 0.08) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.unit_size = 4.0
	p.max_distance = 30.0
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	return p

## 내 몸에서 나는 소리 (위치 없음)
func play(sound: String, volume_db := 0.0, pitch_jitter := 0.08) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

## 아직 나고 있는 소리를 끈다 (이미 끝나 사라진 소리여도 괜찮다)
## 인자에 타입(Node)을 붙이면 안 된다: 소리가 끝나 지워진 노드를 넘기면 함수에 들어가기도 전에
## "previously freed" 타입 오류로 멈춘다 (12/9 플테: 뒤지다 손을 뗄 때 에러). 타입 없이 받고 안에서 확인한다
func stop(p) -> void:
	if p != null and is_instance_valid(p) and not p.is_queued_for_deletion():
		p.queue_free()
