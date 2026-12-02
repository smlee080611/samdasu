extends Area3D
## 케미라이트 묶음. 밟으면 케미라이트가 늘어난다. (교대할 때 앞사람이 굳은 자리에 남기도 한다)

@export var amount := 3

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(b: Node) -> void:
	if b.is_in_group("player") and not _take(b):
		GameState.say("케미라이트 묶음. 이미 %d개라 더는 못 든다." % b.max_chemlights)   # 말없이 안 주워지면 고장처럼 보인다

## 밟고 선 채로 케미라이트를 던져 자리가 나면 그때 주워진다 (예전엔 밖으로 나갔다 다시 밟아야 했다)
func _physics_process(_dt: float) -> void:
	for b in get_overlapping_bodies():
		if b.is_in_group("player"):
			_take(b)

func _take(b: Node) -> bool:
	var take: int = mini(amount, b.max_chemlights - b.chemlights)   # 들 수 있는 만큼만. 나머지는 남는다
	if take <= 0:
		return false
	b.chemlights += take
	amount -= take
	b._update_hand_stick()
	Sfx.play("snap", -10.0)
	GameState.say("케미라이트 %d개." % take)
	if amount <= 0:
		queue_free()
	return true
