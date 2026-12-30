extends SceneTree
## Fast, deterministic check of actual rules + simulated rider on every note.
## Pass a private manifest path to additionally test local songs and audio decoding.
func _initialize() -> void:
	var charts: Array = [BeatChart.demo()]
	var paths := OS.get_cmdline_user_args()
	if not paths.is_empty():
		var result := BeatChart.read_library(paths[0])
		if not result.error.is_empty():
			printerr(result.error)
			quit(1)
			return
		charts.append_array(result.tracks)
		for chart in result.tracks:
			var audio := AudioStreamMP3.load_from_file(chart.audio)
			if audio == null or absf(audio.get_length()-float(chart.duration)) > 2.0:
				printerr("Audio mismatch: ",chart.title)
				quit(1)
				return
	for chart in charts:
		for difficulty in ["easy","standard","hard"]:
			var rules := BeatLogic.new()
			rules.configure(difficulty,"separate","steady",35,150)
			rules.set_track(chart)
			var r := SimulatedRider.new()
			r.automatic=true
			r.reset(rules)
			var dt := 1.0 / 60.0
			for tick in range(1,ceili(float(chart.duration)/dt)+1):
				r.step(rules,dt)
				rules.advance(tick*dt,r.rpm,r.resistance,r.watts,true)
			if rules.hits != chart.notes.size() or rules.misses > 0 or rules.earned <= 0:
				printerr(chart.title," ",difficulty," unexpected result: ",rules.hits,"/",chart.notes.size()," hits, ",rules.misses," misses")
				quit(1)
				return
		print(chart.title,": all three timings — ",chart.notes.size()," hits each")
	var rules := BeatLogic.new()
	rules.configure("standard","separate","steady",35,150)
	var rider := SimulatedRider.new()
	rider.reset(rules)
	rider.set_lane(rules,4)
	rider.adjust_rpm(7)
	rider.step(rules,0.1)
	if rules.select_lane(rider.resistance)!=4 or rider.rpm!=87 or rider.watts<=0:
		printerr("Keyboard input simulation failure.")
		quit(1)
		return
	print("Manual lane, cadence and power checks passed.")
	quit()
