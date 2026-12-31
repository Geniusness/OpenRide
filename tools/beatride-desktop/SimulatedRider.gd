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
		desired_lane = rules.locked_route if rules.route_is_locked(n) else int(n.lane)
		desired_rpm = rules.target_rpm(n)
		if str(n.get("kind","pulse")) == "charge":
			var required := rules.charge_target(n,desired_lane)*80.0 / maxf(1.0,30.0+rules.resistance_for_lane(desired_lane)*3.0)
			desired_rpm = clampf(maxf(desired_rpm,required+3.0),35.0,120.0)
	if automatic:
		resistance = move_toward(resistance, rules.resistance_for_lane(desired_lane), 24.0 * dt)
		rpm = move_toward(rpm, desired_rpm, 65.0 * dt)
	# A deterministic fictional effort signal, not Peloton's power formula.
	watts = maxf(0.0, rpm / 80.0 * (30.0 + resistance*3.0))

func set_lane(rules: BeatLogic, target: int) -> void:
	desired_lane = clampi(target, 0, 4)
	resistance = rules.resistance_for_lane(desired_lane)

func adjust_resistance(delta: float) -> void:
	resistance = clampf(resistance + delta, 0, 100)

func adjust_rpm(delta: float) -> void:
	rpm = clampf(rpm + delta, 0, 120)

# Step from the song clock, not rendering frame rate. A dropped rendering frame
# must not make the demo miss a note. No synthetic input is applied in manual mode.
func advance_clock(rules: BeatLogic, to: float, render_delta: float) -> void:
	if not automatic:
		step(rules,render_delta)
		rules.advance(to,rpm,resistance,watts,true)
		return
	var gap := to-rules.last_time
	if gap < 0.0 or gap > 1.25:
		step(rules,0.0)
		rules.advance(to,rpm,resistance,watts,true)
		return
	var count := maxi(1,ceili(gap*60.0))
	var from := rules.last_time
	var dt := gap/float(count)
	for i in range(1,count+1):
		step(rules,dt)
		rules.advance(from+gap*float(i)/count,rpm,resistance,watts,true)
