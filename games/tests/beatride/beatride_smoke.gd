extends SceneTree
## Focused smoke: godot --headless --path games --script res://tests/beatride/beatride_smoke.gd
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _initialize() -> void:
	var raw := {"title":"Original test chart","artist":"Test","duration":10,"notes":[{"t":1,"lane":2,"rpm":80},{"t":4,"lane":3,"rpm":80,"hold":2}]}
	raw["bpm"] = 124.0
	raw["beat_offset"] = 0.125
	var chart := BeatChart.parse_track(raw)
	check(chart.get("bpm") == 124.0 and chart.get("beat_offset") == 0.125,"visual beat grid preserved")
	check(not chart.has("error"),"valid chart")
	check(BeatChart.matching([chart],"Original test chart","Test",10) == chart,"match metadata and duration")
	check(BeatChart.matching([chart],"Original test chart","Wrong artist",10).is_empty(),"wrong artist rejected")
	check(BeatChart.matching([chart],"Original test chart","Test",20).is_empty(),"different recording duration rejected")
	var bad := raw.duplicate(true)
	bad.notes[1].lane = 8
	check(BeatChart.parse_track(bad).has("error"),"invalid lane rejected")
	bad = raw.duplicate(true); bad.audio = "../song.mp3"
	check(BeatChart.parse_track(bad).has("error"),"path traversal rejected")
	bad = raw.duplicate(true); bad.notes[1].t = 1.3
	check(BeatChart.parse_track(bad).has("error"),"unsafe dense lane shifts rejected")
	var dense := {"title":"Dense chart","duration":8,"notes":[{"t":1.0,"lane":1,"rpm":62},{"t":1.5,"lane":1,"rpm":62},{"t":2.0,"lane":1,"rpm":62},{"t":2.5,"lane":2,"rpm":62}]}
	check(not BeatChart.parse_track(dense).has("error"),"dense pulses with one lane change allowed")
	dense.notes.append({"t":3.0,"lane":3,"rpm":62})
	check(BeatChart.parse_track(dense).has("error"),"rapid lane reversal rejected")
	var manual := BeatLogic.new()
	manual.configure("standard","separate","steady",35,150)
	var pulse := BeatChart.parse_track({"title":"Manual","duration":5,"notes":[{"t":1,"lane":2,"rpm":62},{"t":2,"lane":2,"rpm":62}]})
	manual.set_track(pulse)
	var off_cadence := manual.advance(1.0,80,35,0,true)
	var on_cadence := manual.advance(2.0,62,35,0,true)
	check(off_cadence > 0.0 and is_equal_approx(on_cadence,off_cadence),"pulse scores independently of cadence match")
	manual = BeatLogic.new()
	manual.configure("standard","separate","steady",35,150)
	manual.set_track(pulse)
	check(manual.advance(1.0,0,35,0,true)==0,"stationary rider gets no points")
	var model := BeatLogic.new()
	model.configure("standard","separate","steady",35,150,4.0)
	model.set_track(chart)
	for frame in range(1,21):
		model.advance(frame*0.05,80,35,100,true)
	check(model.hits == 1 and model.combo == 1 and model.earned > 0,"single pulse")
	for frame in range(21,123):
		model.advance(frame*0.05,80,39,100,true)
	check(model.hits == 2 and model.best_combo == 2,"sustain")
	var points := model.earned
	model.advance(1.0,80,35,100,true)
	check(model.earned == points and model.index == 2,"seek never re-awards")
	model = BeatLogic.new()
	model.configure("hard","combined","light",35,150)
	check(model.workout == 2 and is_equal_approx(model.target_power,90),"combined intensity")
	model.configure("hard","separate","light",35,150)
	check(model.workout == 0 and is_equal_approx(model.target_power,37.5),"separate intensity")
	model.configure("hard","adaptive","light",35,150,4.0)
	var old_window := model.window
	for i in 8:
		model._judge({"kind":"pulse","lane":2},true,1.0,1.0,2)
	check(model.window < old_window and model.workout == 0,"adaptive challenge independent of effort")
	model.set_track(chart)
	model.advance(4.0,80,39,100,false)
	check(model.hits == 8 and model.index == 1,"offline does not score skipped note")
	check(model.select_lane(35.0) == 2,"center lane")
	check(model.select_lane(36.8) == 2,"hysteresis")
	check(model.select_lane(38.0) == 3,"next lane")
	var mixed := BeatChart.parse_track({"title":"Mixed","duration":12,"notes":[{"t":1,"lane":2,"kind":"pulse"},{"t":2,"lane":2,"kind":"flow","rpm":80,"hold":2},{"t":5,"lane":2,"kind":"charge","hold":2},{"t":8,"lane":2,"kind":"charge","hold":2}]})
	var test := BeatLogic.new()
	test.configure("standard","separate","steady",35,150)
	test.set_track(mixed)
	for frame in range(1,201):
		var t := frame*0.05
		test.advance(t,60 if t <= 4 else 80,35,100 if t < 7 else 0,true)
	check(test.hits == 2 and test.misses == 2,"flow fails outside cadence and charge fails below power independently")
	check(test.type_points.pulse > 0 and test.type_points.flow == 0 and test.type_points.charge > 0,"separate scoring buckets")
	check(test.type_hits.charge == 1 and test.type_total.charge == 2,"charge threshold and no over-target reward")
	var legacy := BeatLogic.prepare_notes(BeatChart.demo().notes)
	check(legacy.size() < BeatChart.demo().notes.size(),"legacy conversion groups beat markers")
	check(legacy.any(func(n): return n.kind == "flow") and legacy.any(func(n): return n.kind == "charge"),"legacy charts have both special challenge types")
	var branch := {"t":2.0,"lane":2,"rpm":80.0,"hold":10.0,"kind":"charge","routes":[1,2,3]}
	var scores: Array = []
	for chosen in [1,2,3]:
		var route := BeatLogic.new()
		route.configure("standard","separate","steady",45,150,8.0,"hybrid",true)
		route.notes = [branch]
		route.last_time = 0.0
		for frame in range(1,241):
			route.advance(frame*0.05,80.0,route.resistance_for_lane(chosen),200.0,true)
		check(route.hits==1 and route.earned>0,"route clears")
		scores.append(route.earned)
	check(is_equal_approx(scores[1]/scores[0],1.25) and is_equal_approx(scores[2]/scores[0],1.5),"route multipliers")
	var partial := BeatLogic.new()
	partial.configure("standard","separate","steady",45,150,8.0,"hybrid",true)
	partial.notes=[branch]
	partial.last_time=0.0
	for frame in range(1,121):
		partial.advance(frame*0.05,80.0,partial.resistance_for_lane(1),200.0,true)
	var saved := partial.earned
	check(partial.locked_route==1 and saved>0,"route locks and awards live points")
	partial.advance(4.0,80.0,partial.resistance_for_lane(1),200.0,true)
	check(is_equal_approx(partial.earned,saved),"backward clock never re-awards")
	for frame in range(121,241):
		partial.advance(frame*0.05,80.0,partial.resistance_for_lane(3),200.0,true)
	check(is_equal_approx(partial.earned,saved) and partial.misses==1,"switching route cannot double score; partial points kept")
	var dense_rhythm := BeatLogic.prepare_notes(BeatChart.demo().notes,"rhythm",8.0,true)
	check(dense_rhythm.size()>BeatChart.demo().notes.size(),"denser stable-lane gameplay markers")
	var checkpoints := BeatLogic.new()
	checkpoints.configure("standard","separate","steady",45,150,8.0,"hybrid",true)
	var checkpoint_branch := branch.duplicate(true)
	checkpoint_branch.ticks = [3.0,4.0,5.0,6.0,7.0,8.0,9.0,10.0,11.0]
	checkpoints.notes = [checkpoint_branch]
	checkpoints.last_time = 0.0
	for frame in range(1,241):
		var t := frame*0.05
		checkpoints.advance(t,80,checkpoints.resistance_for_lane(2 if t<=6.0 else 3),200.0,true)
	check(checkpoints.checkpoint_hits==4 and checkpoints.checkpoint_total==9,"checkpoint rewards only locked route")
	var checkpoint_score := checkpoints.earned
	checkpoints.advance(5.0,80,45,200,true)
	check(checkpoints.earned==checkpoint_score,"checkpoint cannot replay after backwards seek")
	print("BeatRide focused checks: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures==0 else 1)
