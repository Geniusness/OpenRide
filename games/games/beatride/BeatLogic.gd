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
var lane_spacing := 8.0
var scoring_mode := "hybrid"
var routes_enabled := true
var locked_route := -1
var qualified_units := 0.0
var available_units := 0.0
var ftp := 150.0
var last_time := -1.0
var progress_time := -1.0
var hold_good := 0.0
var hold_elapsed := 0.0
var hold_cadence_good := 0.0
var type_points := {"pulse":0.0,"flow":0.0,"charge":0.0}
var type_hits := {"pulse":0,"flow":0,"charge":0}
var type_total := {"pulse":0,"flow":0,"charge":0}
var hold_power_good := 0.0
var hold_started := false
var checkpoint_hits := 0
var checkpoint_total := 0
var lane := 2
var target_power := 0.0
var last_judgment_time := -10.0
var last_judgment_lane := 2
var last_judgment_kind := "pulse"
var last_judgment_hit := false

func configure(level: String, strategy: String, intensity: String, center: float, ftp_watts: float, spacing: float = 8.0, scoring: String = "hybrid", branching: bool = true) -> void:
	mode = strategy
	ftp = maxf(30.0, ftp_watts)
	lane_spacing = clampf(spacing,4.0,10.0)
	resistance_center = clampf(center,lane_spacing*2.5,100.0-lane_spacing*2.5)
	scoring_mode = scoring if scoring in ["rhythm","cadence","power","hybrid"] else "hybrid"
	routes_enabled = branching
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
	notes = prepare_notes(chart.get("notes", []),scoring_mode,lane_spacing,routes_enabled)
	index = 0
	combo = 0
	last_result = ""
	last_judgment_time = -10.0
	last_time = at
	progress_time = at
	_reset_hold()
	skip_to(at)

func skip_to(t: float) -> void:
	if t < progress_time:
		return
	progress_time = t
	while index < notes.size() and float(notes[index].t) + float(notes[index].hold) < t:
		index += 1
	_reset_hold()
	combo = 0
	last_time = t

func select_lane(resistance: float) -> int:
	# Five equally spaced bands; hysteresis scales with spacing.
	var x := (resistance - resistance_center + lane_spacing*2.5) / lane_spacing
	var next := clampi(floori(x), 0, 4)
	if next > lane and x < lane + 1 + 0.15:
		return lane
	if next < lane and x > lane - 0.15:
		return lane
	lane = next
	return lane

func resistance_for_lane(i: int) -> float:
	return resistance_center + lane_spacing * (i-2)

func accuracy() -> float:
	return qualified_units / maxf(1.0,available_units)

func target_rpm(note: Dictionary) -> float:
	return clampf(float(note.rpm) + [-5.0, 0.0, 5.0][workout], 50.0, 110.0)

# Existing beatmaps remain the source of beat timestamps and lane phrases.
# Build sustained sections from contiguous runs; no new musical notes are invented.
# Transition gaps are made by omitting early markers, never by moving the song clock.
static func prepare_notes(raw: Array, scoring: String = "hybrid", spacing: float = 8.0, branching: bool = true) -> Array:
	var candidates: Array = []
	var start := 0
	var eligible := 0
	var last_hold_kind := "charge"
	while start < raw.size():
		var end := start+1
		# A long gap, explicit author challenge or lane change ends the run.
		if not raw[start].has("kind"):
			while end < raw.size() and not raw[end].has("kind") and int(raw[end].lane)==int(raw[start].lane) and float(raw[end].t)-float(raw[end-1].t)<=1.8:
				end += 1
		if raw[start].has("kind"):
			candidates.append(raw[start].duplicate(true))
			start = end
			continue
		var at := start
		# Leave the opening marker actionable immediately in every mode.
		if start == 0:
			var opening: Dictionary = raw[at].duplicate(true)
			opening.kind = "pulse"
			opening.generated_pulse = true
			candidates.append(opening)
			at += 1
		while at < end:
			var finish := at+1
			while finish < end and float(raw[finish].t)-float(raw[at].t)<=24.0:
				finish += 1
			var length := float(raw[finish-1].t)-float(raw[at].t)
			var make_hold := scoring != "rhythm" and length >= 5.0
			# Hybrid alternates real sustained rhythm/cadence and power sections,
			# keeping every third eligible section as a beat-marker sequence.
			if scoring == "hybrid" and make_hold and eligible%3 == 2:
				make_hold = false
			if make_hold:
				var kind := "flow" if scoring == "cadence" else ("charge" if scoring == "power" else ("flow" if last_hold_kind == "charge" else "charge"))
				last_hold_kind = kind
				var n: Dictionary = raw[at].duplicate(true)
				n.kind = kind
				n.hold = length
				n.ticks = []
				for i in range(at,finish):
					n.ticks.append(float(raw[i].t))
				# A route is a single choice for the entire section, not a set of
				# simultaneous notes. Offer lower, middle and higher resistance.
				if branching and length >= 7.0 and eligible%2 == 0:
					var mid := clampi(int(n.lane),1,3)
					n.routes = [mid-1,mid,mid+1]
					n.lane = mid
				candidates.append(n)
			else:
				for i in range(at,finish):
					var n: Dictionary = raw[i].duplicate(true)
					n.kind = "pulse"
					n.generated_pulse = true
					candidates.append(n)
			if length >= 5.0:
				eligible += 1
			at = finish
		start = end
	var result: Array = []
	for candidate in candidates:
		var n: Dictionary = candidate
		if not result.is_empty():
			var prev: Dictionary = result.back()
			var from_lanes: Array = prev.get("routes",[int(prev.lane)])
			var to_lanes: Array = n.get("routes",[int(n.lane)])
			var furthest := 0
			for x in from_lanes:
				for y in to_lanes:
					furthest = maxi(furthest,absi(int(x)-int(y)))
			var gap := 0.0 if furthest == 0 else maxf(2.5,1.5+furthest*spacing/4.0)
			var earliest := float(prev.t)+float(prev.hold)+gap
			if float(n.t)<earliest-0.001:
				if not n.has("ticks"):
					continue
				var stop := float(n.t)+float(n.hold)
				var found := false
				for tick in n.ticks:
					if float(tick)>=earliest:
						n.t = float(tick)
						n.hold = stop-float(tick)
						found = true
						break
				if not found or float(n.hold)<3.0:
					continue
				# Do not offer a route if its usable hold was trimmed too short.
				if float(n.hold)<5.0:
					n.erase("routes")
		result.append(n)
	# Add an extra gameplay marker between neighboring authored beat markers,
	# only after transition trimming so resistance-change gaps remain empty.
	# Do not insert markers into explicitly authored challenge sections.
	var dense: Array = []
	for n in result:
		if not dense.is_empty():
			var prev: Dictionary = dense.back()
			var gap := float(n.t)-float(prev.t)
			if n.get("generated_pulse",false) and prev.get("generated_pulse",false) and float(n.hold)==0.0 and float(prev.hold)==0.0 and int(n.lane)==int(prev.lane) and gap>=0.60 and gap<=1.50:
				var middle: Dictionary = prev.duplicate(true)
				middle.t = (float(n.t)+float(prev.t))*0.5
				dense.append(middle)
		if n.has("ticks"):
			var beats: Array = []
			var t0 := float(n.t)
			var t1 := t0+float(n.hold)
			var last := t0
			for tick in n.ticks:
				if float(tick)<=t0+0.001 or float(tick)>t1+0.001:
					continue
				var gap := float(tick)-last
				if gap>=0.60 and gap<=1.50:
					beats.append((last+float(tick))*0.5)
				if float(tick)<t1-0.001:
					beats.append(float(tick))
				last = float(tick)
			n.ticks = beats
		dense.append(n)
	return dense

func route_lanes(note: Dictionary) -> Array:
	return note.get("routes",[int(note.lane)])

func selected_lane(note: Dictionary) -> int:
	if not note.has("routes"):
		return int(note.lane)
	if locked_route >= 0:
		return locked_route
	return lane if lane in route_lanes(note) else int(note.lane)

func route_multiplier(note: Dictionary, chosen: int) -> float:
	if not note.has("routes"):
		return 1.0
	var rank := route_lanes(note).find(chosen)
	return [1.0,1.25,1.5][rank] if rank >= 0 else 0.0

func charge_target(note: Dictionary, chosen: int = -1) -> float:
	var l := selected_lane(note) if chosen < 0 else chosen
	return ftp * [0.40,0.50,0.60][workout] * (0.65+float(l)*0.15)

func combo_multiplier() -> float:
	return 1.0 + minf(1.0,floorf(combo/8.0)*0.25)

func in_resistance_band(resistance: float) -> bool:
	return absf(resistance-resistance_center)<=lane_spacing*2.5+0.6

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
	if t < progress_time:
		return 0.0
	if not valid:
		skip_to(t)
		return 0.0
	if t < last_time-0.08 or t-last_time>1.25:
		skip_to(t)
		return 0.0
	var previous := last_time
	var dt := clampf(t-previous,0.0,0.2)
	last_time = t
	progress_time = t
	var points := 0.0
	while index<notes.size():
		var n: Dictionary = notes[index]
		var at := float(n.t)
		var hold := float(n.hold)
		var kind := str(n.get("kind","pulse"))
		var hit_window := window
		if index+1<notes.size():
			hit_window = minf(window,maxf(0.08,(float(notes[index+1].t)-at)*0.8))
		if t<at-hit_window:
			break
		var pedaling := rpm>=35.0 and in_resistance_band(resistance)
		if hold>0.0:
			var elapsed := clampf(minf(t,at+hold)-maxf(previous,at),0.0,dt)
			if elapsed>0.0:
				hold_started = true
				hold_elapsed += elapsed
				# Commit to the first valid route during the section.
				if n.has("routes") and locked_route<0 and pedaling and lane in route_lanes(n):
					locked_route = lane
				var selected := selected_lane(n)
				var qualifies := false
				var match_input := lane==selected and pedaling and (not n.has("routes") or locked_route>=0)
				if match_input:
					hold_good += elapsed
					var cadence_match := absf(rpm-target_rpm(n))<=rpm_tolerance
					var power_match := watts>=charge_target(n,selected)
					if cadence_match:
						hold_cadence_good += elapsed
					if power_match:
						hold_power_good += elapsed
					qualifies = (kind=="pulse") or (kind=="flow" and cadence_match) or (kind=="charge" and power_match)
					if qualifies:
						# Earn continuously; temporary misses pause scoring rather than
						# deleting points earned earlier in a long challenge.
						var gained := elapsed*90.0*route_multiplier(n,selected)*combo_multiplier()
						points += gained
						type_points[kind] += gained
				# Score each crossed checkpoint once without changing the hold's
				# clearance, accuracy weighting or combo. No points during a gap.
				for tick in n.get("ticks",[]):
					if float(tick)<=previous or float(tick)>t or float(tick)<=at or float(tick)>=at+hold:
						continue
					checkpoint_total += 1
					if not qualifies or float(tick)<t-dt-0.001:
						continue
					checkpoint_hits += 1
					var bonus := 25.0*route_multiplier(n,selected)*combo_multiplier()
					points += bonus
					type_points[kind] += bonus
					last_judgment_time = t
					last_judgment_lane = selected
					last_judgment_kind = kind
					last_judgment_hit = true
					last_result = "BEAT +%d" % roundi(bonus)
			if t<at+hold:
				break
			var fraction := active_fraction(n)
			_judge(n,fraction>=0.65,fraction,hold,selected_lane(n))
		elif t>=at and t<=at+hit_window and lane==int(n.lane) and pedaling:
			var gained := (80.0+10.0*float(n.lane))*combo_multiplier()
			# Short transitional markers are secondary in sustained scoring modes.
			if scoring_mode in ["cadence","power"]:
				gained *= 0.25
			points += gained
			type_points[kind] += gained
			_judge(n,true,1.0,1.0,int(n.lane))
		elif t>at+hit_window:
			_judge(n,false,0.0,1.0,int(n.lane))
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
	locked_route = -1

func _judge(note: Dictionary, hit: bool, fraction: float, units: float, chosen: int) -> void:
	var kind := str(note.get("kind","pulse"))
	type_total[kind] += 1
	qualified_units += fraction*units
	available_units += units
	last_judgment_time = last_time
	last_judgment_lane = chosen
	last_judgment_kind = kind
	last_judgment_hit = hit
	if hit:
		hits += 1
		combo += 1
		best_combo = maxi(combo,best_combo)
		type_hits[kind] += 1
		last_result = kind.to_upper()+" HIT"
	else:
		misses += 1
		combo = 0
		last_result = kind.to_upper()+" PARTIAL" if fraction>0.0 else kind.to_upper()+" MISSED"
	if mode=="adaptive" and (hits+misses)%8==0:
		var direction := -1.0 if accuracy()>0.88 else (1.0 if accuracy()<0.65 else 0.0)
		window = clampf(window+direction*0.07,0.35,0.95)
		rpm_tolerance = clampf(rpm_tolerance+direction,7.0,16.0)
