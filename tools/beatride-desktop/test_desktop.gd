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
				rules.configure(difficulty,"separate","steady",45,150,8.0,mode,true,2,"tempo")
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
		for level in range(1,6):
			var blocks := BeatLogic.lane_blocks(chart.notes,level,true)
			var last_block := -1
			var start := -1000.0
			for n in blocks:
				if not n.has("group"):
					continue
				if int(n.group)!=last_block:
					var minimum: float = [60.0,30.0,20.0,10.0,6.0][level-1]
					if last_block>=0 and float(n.t)-start<minimum-0.001:
						printerr("Lane block shorter than selected dwell time.")
						quit(1)
						return
					start = float(n.t)
					last_block = int(n.group)
		var fixed := BeatLogic.new()
		fixed.configure("standard","separate","steady",45,150,8,"hybrid",true,2,"fixed")
		fixed.set_track(chart)
		var adaptive := BeatLogic.new()
		adaptive.configure("standard","separate","steady",45,150,8,"hybrid",true,2,"tempo")
		adaptive.set_track(chart)
		if adaptive.resistance_center>fixed.resistance_center or adaptive.resistance_for_lane(4)-adaptive.resistance_for_lane(0)!=32.0:
			printerr("Tempo scaling changed lane spacing or raised resistance.")
			quit(1)
			return
		print("  Lane movement levels 1–5; center ",fixed.resistance_center," fixed / ",adaptive.resistance_center," tempo")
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
	# A rider choosing the lower route must remain eligible for all markers
	# in that block, then regain a choice at the next block.
	var choice := BeatLogic.new()
	choice.configure("standard","separate","steady",45,150,8,"hybrid",true,2,"fixed")
	choice.set_track({"notes":[]})
	choice.notes = [
		{"t":1.0,"hold":0.0,"lane":2,"rpm":80.0,"kind":"pulse","group":0,"routes":[1,2,3]},
		{"t":2.0,"hold":2.0,"lane":2,"rpm":80.0,"kind":"flow","group":0,"routes":[1,2,3]},
		{"t":5.0,"hold":0.0,"lane":2,"rpm":80.0,"kind":"pulse","group":0,"routes":[1,2,3]},
		{"t":12.0,"hold":0.0,"lane":2,"rpm":80.0,"kind":"pulse","group":1,"routes":[1,2,3]}]
	for i in range(1,245):
		var t := float(i)*0.05
		choice.advance(t,80.0,choice.resistance_for_lane(1 if t<6 else 3),150.0,true)
	if choice.hits!=4 or choice.misses!=0:
		printerr("Route lock did not persist through the section or release at its boundary.")
		quit(1)
		return
	print("Persistent route and block transition passed.")
	quit()
