class_name BeatLogic
extends RefCounted
## Pure rules. The song clock is supplied by the player, never integrated from cadence.
var notes: Array = []
var index := 0
var hits := 0
var misses := 0
var combo := 0
var best_combo := 0
var earned := 0.0
var last_result := ""
var window := 0.55
var rpm_tolerance := 9.0
var workout := 1
var mode := "separate"
var resistance_center := 35.0
var ftp := 150.0
var last_time := -1.0
var hold_good := 0.0
var hold_elapsed := 0.0
var hold_cadence_good := 0.0
var hold_started := false
var lane := 2
var target_power := 0.0

func configure(level: String, strategy: String, intensity: String, center: float, ftp_watts: float) -> void:
	mode = strategy
	ftp = maxf(30.0, ftp_watts)
	resistance_center = clampf(center, 15, 75)
	var difficulty_index := maxi(0, ["easy", "standard", "hard"].find(level))
	workout = maxi(0, ["light", "steady", "strong"].find(intensity))
	if mode == "combined":
		workout = difficulty_index
	window = [0.85, 0.55, 0.35][difficulty_index]
	rpm_tolerance = [14.0, 10.0, 7.0][difficulty_index]
	if mode == "adaptive":
		window = 0.7
		rpm_tolerance = 12.0
	target_power = ftp * [0.25, 0.40, 0.60][workout]

func set_track(chart: Dictionary, at: float = 0.0) -> void:
	notes = chart.get("notes", [])
	index = 0
	combo = 0
	last_result = ""
	last_time = at
	_reset_hold()
	skip_to(at)

func skip_to(t: float) -> void:
	while index < notes.size() and float(notes[index].t) + float(notes[index].hold) < t:
		index += 1
	_reset_hold()
	combo = 0
	last_time = t

func select_lane(resistance: float) -> int:
	# Five 4-point lanes inside a rider-selected 20-point band with 0.6% hysteresis.
	var x := (resistance - resistance_center + 10.0) / 4.0
	var next := clampi(floori(x), 0, 4)
	if next > lane and x < lane + 1 + 0.15:
		return lane
	if next < lane and x > lane - 0.15:
		return lane
	lane = next
	return lane

func resistance_for_lane(i: int) -> float:
	return resistance_center - 8.0 + 4.0 * i

func accuracy() -> float:
	return float(hits) / maxf(1.0, hits + misses)

func target_rpm(note: Dictionary) -> float:
	return clampf(float(note.rpm) + [-5.0, 0.0, 5.0][workout], 50.0, 110.0)

func advance(t: float, rpm: float, resistance: float, watts: float, valid: bool) -> float:
	select_lane(resistance)
	if not valid:
		skip_to(t)
		return 0.0
	if t < last_time - 0.08 or t - last_time > 1.25:
		# Seek/resume: never replay awarded notes, never gift points on skipped notes.
		skip_to(t)
		return 0.0
	var dt := clampf(t - last_time, 0.0, 0.2)
	last_time = t
	var points := 0.0
	while index < notes.size():
		var n: Dictionary = notes[index]
		var at := float(n.t)
		var hold := float(n.hold)
		# Steering is the primary scoring action; keeping the cadence in range
		# and reaching target power add bonuses rather than silently rejecting hits.
		var match_input := lane == int(n.lane) and rpm >= 35.0 and absf(resistance - resistance_center) <= 10.6
		var cadence_match := absf(rpm - target_rpm(n)) <= rpm_tolerance
		# Nearby pulses must not be blocked behind an expired earlier note.
		var hit_window := window
		if index+1 < notes.size():
			hit_window = minf(window,maxf(0.08,(float(notes[index+1].t)-at)*0.8))
		if t < at - hit_window:
			break
		if hold > 0.0:
			if t >= at and t <= at + hold:
				hold_started = true
				hold_elapsed += dt
				if match_input:
					hold_good += dt
					if cadence_match:
						hold_cadence_good += dt
			if t < at + hold:
				break
			var cleared := hold_started and hold_elapsed >= hold * 0.70 and hold_good >= hold * 0.65
			points += _judge(cleared, hold_good >= hold * 0.9, watts, hold_cadence_good >= hold * 0.65)
		elif t >= at and t <= at + hit_window and match_input:
			points += _judge(true, absf(t - at) <= hit_window * 0.4, watts, cadence_match)
		elif t > at + hit_window:
			points += _judge(false, false, watts)
		else:
			break
		index += 1
		_reset_hold()
	earned += points
	return points

func _reset_hold() -> void:
	hold_good = 0.0
	hold_elapsed = 0.0
	hold_cadence_good = 0.0
	hold_started = false

func _judge(hit: bool, perfect: bool, watts: float, cadence_match := true) -> float:
	var points := 0.0
	if hit:
		hits += 1
		combo += 1
		best_combo = maxi(combo, best_combo)
		last_result = ("BEAT LOCK" if perfect else "CADENCE HIT") if cadence_match else "LANE HIT"
		var multiplier := 1.0 + minf(3.0, floorf(combo / 8.0) * 0.5)
		# Small bounded power bonus, never a requirement to play or a reason to exceed one's targets.
		var bonus := 15.0 if watts >= target_power else 0.0
		points = ((80.0 if perfect else 55.0) + (20.0 if cadence_match else 0.0) + bonus) * multiplier
	else:
		misses += 1
		combo = 0
		last_result = "MISSED"
	if mode == "adaptive" and (hits + misses) % 8 == 0:
		var direction := -1.0 if accuracy() > 0.88 else (1.0 if accuracy() < 0.65 else 0.0)
		window = clampf(window + direction * 0.07, 0.35, 0.95)
		rpm_tolerance = clampf(rpm_tolerance + direction, 7.0, 16.0)
	return points
