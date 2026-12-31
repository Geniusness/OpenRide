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
var type_points := {"pulse":0.0,"flow":0.0,"charge":0.0}
var type_hits := {"pulse":0,"flow":0,"charge":0}
var type_total := {"pulse":0,"flow":0,"charge":0}
var hold_power_good := 0.0
var hold_started := false
var lane := 2
var target_power := 0.0
var last_judgment_time := -10.0
var last_judgment_lane := 2
var last_judgment_kind := "pulse"
var last_judgment_hit := false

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
	notes = prepare_notes(chart.get("notes", []))
	index = 0
	combo = 0
	last_result = ""
	last_judgment_time = -10.0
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

# Legacy charts retain every marker and lane-change gap. Selected stable
# runs become continuous cadence/power intervals between adjacent markers.
# Explicit author-specified kinds always override automatic classification.
static func prepare_notes(raw: Array) -> Array:
	var result := raw.duplicate(true)
	var start := 0
	var eligible := 0
	var last_charge := -40.0
	while start < result.size():
		var end := start + 1
		while end < result.size() and int(result[end].lane) == int(result[start].lane):
			end += 1
		var kind := "pulse"
		if end-start >= 3:
			# Schedule power on available higher lanes rather than depending on
			# a phrase modulo that can leave an entire opening without Charge.
			var can_charge := int(result[start].lane) >= 2 and float(result[start].t)-last_charge >= 32.0
			if can_charge:
				kind = "charge"
			elif eligible % 3 != 2:
				kind = "flow"
			eligible += 1
		for i in range(start,end):
			var n: Dictionary = result[i]
			if n.has("kind"):
				continue
			n.kind = "pulse"
			# Leave the first and last markers as ordinary pulses for transitions.
			if kind != "pulse" and i > start and i+1 < end:
				var gap := float(result[i+1].t)-float(n.t)
				if gap >= 0.25 and gap <= 1.8:
					n.kind = kind
					n.hold = maxf(float(n.hold),gap-0.035)
					if kind == "charge":
						last_charge = float(n.t)
		start = end
	return result

func charge_target(note: Dictionary) -> float:
	# Bounded rider-relative threshold, with an easier target in lighter lanes.
	return ftp * [0.35,0.45,0.55][workout] * (0.8 + float(note.lane)*0.1)

func challenge_text(note: Dictionary) -> String:
	match str(note.get("kind","pulse")):
		"flow":
			var rpm := target_rpm(note)
			return "FLOW  %d–%d RPM" % [roundi(rpm-rpm_tolerance),roundi(rpm+rpm_tolerance)]
		"charge":
			return "CHARGE  ≥ %d W" % ceili(charge_target(note))
		_:
			return "PULSE  LANE %d" % (int(note.lane)+1)

func active_fraction(note: Dictionary) -> float:
	var good := hold_good
	match str(note.get("kind","pulse")):
		"flow": good = hold_cadence_good
		"charge": good = hold_power_good
	return clampf(good/maxf(0.001,float(note.hold)),0.0,1.0)

func advance(t: float, rpm: float, resistance: float, watts: float, valid: bool) -> float:
	select_lane(resistance)
	if not valid:
		skip_to(t)
		return 0.0
	if t < last_time - 0.08 or t - last_time > 1.25:
		skip_to(t)
		return 0.0
	var previous := last_time
	var dt := clampf(t - previous, 0.0, 0.2)
	last_time = t
	var points := 0.0
	while index < notes.size():
		var n: Dictionary = notes[index]
		var at := float(n.t)
		var hold := float(n.hold)
		var kind := str(n.get("kind","pulse"))
		var match_input := lane == int(n.lane) and rpm >= 35.0 and absf(resistance - resistance_center) <= 10.6
		var cadence_match := absf(rpm - target_rpm(n)) <= rpm_tolerance
		var power_match := watts >= charge_target(n)
		var hit_window := window
		if index+1 < notes.size():
			hit_window = minf(window,maxf(0.08,(float(notes[index+1].t)-at)*0.8))
		if t < at - hit_window:
			break
		if hold > 0.0:
			var elapsed := clampf(minf(t,at+hold)-maxf(previous,at),0.0,dt)
			if elapsed > 0.0:
				hold_started = true
				hold_elapsed += elapsed
				if match_input:
					hold_good += elapsed
					if cadence_match:
						hold_cadence_good += elapsed
					if power_match:
						hold_power_good += elapsed
			if t < at + hold:
				break
			var good := hold_good
			if kind == "flow":
				good = hold_cadence_good
			elif kind == "charge":
				good = hold_power_good
			var fraction := clampf(good/hold,0.0,1.0)
			points += _score_challenge(n,fraction >= 0.65,fraction)
		elif t >= at and t <= at + hit_window and match_input:
			points += _score_challenge(n,true,1.0)
		elif t > at + hit_window:
			points += _score_challenge(n,false,0.0)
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
	hold_power_good = 0.0
	hold_started = false

func _score_challenge(note: Dictionary, hit: bool, fraction: float) -> float:
	var kind := str(note.get("kind","pulse"))
	type_total[kind] += 1
	last_judgment_time = last_time
	last_judgment_lane = int(note.lane)
	last_judgment_kind = kind
	last_judgment_hit = hit
	var points := 0.0
	if hit:
		hits += 1
		combo += 1
		best_combo = maxi(combo, best_combo)
		type_hits[kind] += 1
		last_result = kind.to_upper() + " HIT"
		var multiplier := 1.0 + minf(1.0, floorf(combo / 8.0) * 0.25)
		var base := 80.0 + 10.0*float(note.lane) if kind == "pulse" else 100.0
		points = base * clampf(fraction,0.0,1.0) * multiplier
		type_points[kind] += points
	else:
		misses += 1
		combo = 0
		last_result = kind.to_upper() + " MISSED"
	if mode == "adaptive" and (hits + misses) % 8 == 0:
		var direction := -1.0 if accuracy() > 0.88 else (1.0 if accuracy() < 0.65 else 0.0)
		window = clampf(window + direction * 0.07, 0.35, 0.95)
		rpm_tolerance = clampf(rpm_tolerance + direction, 7.0, 16.0)
	return points
