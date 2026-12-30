extends SceneTree
## Focused smoke: godot --headless --path games --script res://tests/beatride/beatride_smoke.gd
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _initialize() -> void:
	var raw := {"title":"Original test chart","artist":"Test","duration":10,"notes":[{"t":1,"lane":2,"rpm":80},{"t":4,"lane":3,"rpm":80,"hold":2}]}
	var chart := BeatChart.parse_track(raw)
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
	var model := BeatLogic.new()
	model.configure("standard","separate","steady",35,150)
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
	model.configure("hard","adaptive","light",35,150)
	var old_window := model.window
	for i in 8:
		model._judge(true,true,0)
	check(model.window < old_window and model.workout == 0,"adaptive challenge independent of effort")
	model.set_track(chart)
	model.advance(4.0,80,39,100,false)
	check(model.hits == 8 and model.index == 1,"offline does not score skipped note")
	check(model.select_lane(35.0) == 2,"center lane")
	check(model.select_lane(36.8) == 2,"hysteresis")
	check(model.select_lane(38.0) == 3,"next lane")
	print("BeatRide focused checks: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures==0 else 1)
