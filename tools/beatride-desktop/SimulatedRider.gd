class_name SimulatedRider
extends RefCounted
## Pure desktop test input; no InputBus access or real-bike output.
var rpm := 80.0
var resistance := 35.0
var watts := 0.0
var automatic := false
var desired_lane := 2
var desired_rpm := 80.0

func reset(rules: BeatLogic) -> void:
	resistance = rules.resistance_center
	desired_lane = 2
	rpm = 80.0
	desired_rpm = rpm
	watts = 0.0

func step(rules: BeatLogic, dt: float) -> void:
	if automatic and rules.index < rules.notes.size():
		var n: Dictionary = rules.notes[rules.index]
		desired_lane = int(n.lane)
		desired_rpm = rules.target_rpm(n)
		if str(n.get("kind","pulse")) == "charge":
			var required := rules.charge_target(n)*80.0 / maxf(1.0,(rules.resistance_for_lane(desired_lane)-10.0)*4.0)
			desired_rpm = clampf(maxf(desired_rpm,required+3.0),35.0,120.0)
	if automatic:
		resistance = move_toward(resistance, rules.resistance_for_lane(desired_lane), 24.0 * dt)
		rpm = move_toward(rpm, desired_rpm, 65.0 * dt)
	# A deterministic fictional effort signal, not Peloton's power formula.
	watts = maxf(0.0, rpm / 80.0 * (resistance - 10.0) * 4.0)

func set_lane(rules: BeatLogic, target: int) -> void:
	desired_lane = clampi(target, 0, 4)
	resistance = rules.resistance_for_lane(desired_lane)

func adjust_resistance(delta: float) -> void:
	resistance = clampf(resistance + delta, 0, 100)

func adjust_rpm(delta: float) -> void:
	rpm = clampf(rpm + delta, 0, 120)
