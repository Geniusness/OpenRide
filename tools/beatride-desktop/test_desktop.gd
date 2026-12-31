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
		for mode in ["rhythm","cadence","power","hybrid"]:
			for difficulty in ["easy","standard","hard"]:
				var rules := BeatLogic.new()
				rules.configure(difficulty,"separate","steady",45,150,8.0,mode,true)
				rules.set_track(chart)
				if difficulty=="standard" and mode=="hybrid":
					var checkpoints := 0
					for n in rules.notes:
						checkpoints += n.get("ticks",[]).size()
					print("  Hybrid: ", rules.notes.size()," challenge markers + ",checkpoints," scoreable checkpoints; ",rules.notes.filter(func(n): return n.has("routes")).size()," route choices")
				var r := SimulatedRider.new()
				r.automatic=true
				r.reset(rules)
				var tick := 0
				var song_time := 0.0
				while song_time < float(chart.duration):
					var dt := 0.40 if tick%113 == 0 else (0.045 if tick%9 == 0 else 1.0/60.0)
					song_time = minf(float(chart.duration),song_time+dt)
					r.advance_clock(rules,song_time,dt)
					tick += 1
				if rules.checkpoint_hits != rules.checkpoint_total or rules.hits != rules.notes.size() or rules.misses > 0 or rules.earned <= 0 or (mode=="cadence" and rules.type_hits.flow==0) or (mode=="power" and rules.type_hits.charge==0) or (mode=="rhythm" and (rules.type_hits.flow!=0 or rules.type_hits.charge!=0)):
					printerr(chart.title," ",mode," ",difficulty," result: ",rules.hits,"/",rules.notes.size()," hits, ",rules.misses," misses, ",rules.type_hits)
					quit(1)
					return
		print(chart.title,": four scoring modes × three difficulties passed")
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
