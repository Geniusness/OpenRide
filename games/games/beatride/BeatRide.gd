extends Game
## OpenRide adapter: reads only InputBus, uses the existing Session and award() contracts.
const LIBRARY_FILE := "user://beatride/library.json"
var logic: BeatLogic
var highway: BeatHighway
var player: AudioStreamPlayer
var chart: Dictionary = {}
var tracks: Array = []
var source := "external"
var playlist := false
var track_index := 0
var clock := 0.0
var message := ""
var media_key := ""
var media_snapshot := {}
var media_seen := false
var local_started := false
var intermission := 0.0
var complete := false
var audio_length := 0.0
var last_valid := false
var local_tracks: Array = []
var local_error := ""

func info() -> GameInfo:
	var i := GameInfo.new()
	i.id = "beatride"
	i.title = "BeatRide"
	i.how_to = "Choose your route with resistance. Hold the cadence or power target."
	i.supports = ["minutes", "open"]
	i.roles = [] # Song sessions are not randomly inserted into workout circuits.
	i.tracker_mode = "off"
	i.timed_end_mode = "game"
	i.effort_in_just_ride = false
	i.stars_per_minute = true
	i.star_thresholds = {"easy":[500,1200,2400],"standard":[500,1200,2400],"hard":[500,1200,2400]}
	i.options = [
		{"key":"source","label":"Music source","choices":["external","local","training"],"labels":["Music app","Local library","Silent practice"],"default":"local" if FileAccess.file_exists(LIBRARY_FILE) else "training","where":"hub"},
		{"key":"play_mode","label":"Session","choices":["single","playlist"],"labels":["One song","Playlist"],"default":"single","where":"hub"},
		{"key":"scoring","label":"Scoring mode","choices":["hybrid","rhythm","cadence","power"],"labels":["Hybrid","Rhythm","Cadence","Power"],"default":"hybrid","where":"hub"},
		{"key":"routes","label":"Route choice","choices":["on","off"],"labels":["On","Off"],"default":"on","where":"hub"},
		{"key":"movement","label":"Lane changes","choices":["1","2","3","4","5"],"labels":["1 · Rare","2 · Relaxed","3 · Balanced","4 · Frequent","5 · Rapid"],"default":"2","where":"hub"},
		{"key":"profile","label":"Resistance profile","choices":["tempo","fixed"],"labels":["Tempo adaptive","Fixed"],"default":"tempo","where":"hub"},
		{"key":"look","label":"Visual theme","choices":["festival","fantasy","arcade","performance"],"labels":["Neon festival","Fantasy main stage","Retro arcade","Performance"],"default":"fantasy","where":"hub","group":"Stage appearance"},
		{"key":"lighting","label":"Stage lighting","choices":["normal","reduced"],"labels":["Normal","Reduced motion & light"],"default":"normal","where":"hub","group":"Stage appearance"},
		{"key":"strategy","label":"Difficulty mode","choices":["separate","combined","adaptive"],"labels":["Separate","Combined","Adaptive"],"default":"separate","where":"hub","group":"Ride calibration"},
		{"key":"intensity","label":"Workout intensity","choices":["light","steady","strong"],"labels":["Light","Steady","Strong"],"default":"steady","where":"hub","group":"Ride calibration"},
		{"key":"resistance","label":"Resistance center","choices":["25","35","45","55"],"labels":["25%","35%","45%","55%"],"default":"45","where":"hub","group":"Ride calibration"},
		{"key":"spacing","label":"Resistance lane spacing","choices":["4","6","8","10"],"labels":["4%","6%","8%","10%"],"default":"8","where":"hub","group":"Ride calibration"},
	]
	i.summary_stats = [{"key":"hits","label":"Hits"},{"key":"accuracy_pct","label":"Accuracy","suffix":"%"},{"key":"best_combo","label":"Best combo"},{"key":"pulse_points","label":"Rhythm"},{"key":"flow_points","label":"Flow"},{"key":"charge_points","label":"Charge"}]
	return i

func target_text(_seg: Dictionary) -> String:
	return "Set your comfortable resistance center in More options."

func _ready() -> void:
	highway = BeatHighway.new()
	add_child(highway)
	player = AudioStreamPlayer.new()
	player.bus = BeatStageAudio.setup("Music")
	add_child(player)

func _on_prepare(_seg: Dictionary) -> void:
	source = option("source")
	playlist = option("play_mode") == "playlist"
	logic = BeatLogic.new()
	var ftp := float(params.get("ftp_watts", Session.hub.get("rider", {}).get("ftp_watts", 150)))
	logic.configure(difficulty, option("strategy"), option("intensity"), float(option("resistance")), ftp, float(option("spacing")), option("scoring"), option("routes") == "on", int(option("movement")), option("profile"))
	highway.rules = logic
	highway.style = option("look")
	highway.reduced_effects = option("lighting") == "reduced"
	# Do not mix the previous mini-game's music with an external or local song.
	AudioDirector.stop_music(0.1)
	var library_path := LIBRARY_FILE
	if InputBus.is_simulated():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--beatride-library="):
				library_path = arg.trim_prefix("--beatride-library=")
	var library := BeatChart.read_library(library_path)
	tracks = library.tracks
	local_error = str(library.error)
	local_tracks = tracks.filter(func(t): return not str(t.audio).is_empty())
	track_index = 0
	complete = false
	media_key = ""
	media_seen = false
	last_valid = false
	local_started = false
	intermission = 0.0
	chart = {}
	clock = 0.0
	highway.chart = {}
	message = "Ready"
	# Bests are separated by source and difficulty strategy, not compared across these modes.
	variant = "v6-%s-%s-%s-%s-%s-%s-%s-%s-%s" % [source, option("strategy"), option("intensity"), option("resistance"), option("spacing"), option("scoring"), option("routes"), option("movement"), option("profile")]
	if source == "training":
		_set_chart(BeatChart.demo(),0.0)
	elif source == "local":
		_prepare_local()
	else:
		message = "Start a track in your music app"
	_display()

func _on_start() -> void:
	if source == "local":
		_start_local()
	elif source == "external":
		_sync_external()
	_display()

func _on_frame(delta: float) -> void:
	if complete:
		return
	var valid := InputBus.sensors_ok
	if source == "external":
		_sync_external()
		if complete:
			return
		if chart.is_empty() or not bool(media_snapshot.get("clock_running",false)):
			_display()
			return
		clock = _external_position(media_snapshot)
		if clock < 0:
			message = "Waiting for playback timing"
			_display()
			return
	elif source == "local":
		if intermission>0.0:
			if valid and not InputBus.rider_music:
				intermission = maxf(0.0,intermission-delta)
			message = "NEXT SONG IN %ds  ·  Center %d%%" % [ceili(intermission),roundi(logic.resistance_center)]
			if not valid or InputBus.rider_music:
				message = "Reconnect bike / pause other music to continue"
			if intermission<=0.0:
				_start_local()
			_display()
			return
		if not local_started:
			_display()
			return
		var can_play := valid and not InputBus.rider_music
		player.stream_paused = not can_play
		player.volume_db = 0.0 if AudioDirector.music_enabled else -80.0
		if not can_play:
			message = "Pause other music / reconnect bike to continue"
			_display()
			return
		if player.playing:
			clock = maxf(0.0,player.get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency())
		else:
			clock = audio_length
	else:
		if valid:
			clock += delta
	if not chart.is_empty():
		if not last_valid and valid:
			logic.skip_to(clock)
		var points := logic.advance(clock,InputBus.cadence,InputBus.resistance,InputBus.power,valid)
		award(points)
		last_valid = valid
		message = "Choose a route • Hold the target" if valid else "Bike sensors offline"
		if clock >= float(chart.duration)-0.02:
			_next_or_finish()
	_update_stats()
	_display()

func _on_pause() -> void:
	if is_instance_valid(player):
		player.stream_paused = true
	last_valid = false

func _on_resume() -> void:
	if is_instance_valid(player):
		player.stream_paused = false
	# External player keeps its own transport state. Resuming skips elapsed chart notes.
	last_valid = false

func _on_option_changed(key: String, value: String) -> void:
	if key == "look":
		highway.style = value
		highway.queue_redraw()
	elif key == "lighting":
		highway.reduced_effects = value == "reduced"
		highway.queue_redraw()

func _on_finish_requested() -> void:
	_finish_song()

func _set_chart(next_chart: Dictionary, at: float) -> void:
	chart = next_chart
	clock = maxf(0.0,at)
	logic.set_track(chart,clock)
	highway.chart = chart
	last_valid = false

func _prepare_local() -> void:
	local_started = false
	player.stop()
	player.stream = null
	if local_tracks.is_empty():
		message = local_error if not local_error.is_empty() else "No local songs in library"
		return
	var t: Dictionary = local_tracks[track_index]
	var path := str(t.audio)
	if not FileAccess.file_exists(path):
		message = "Missing local audio: " + path.get_file()
		return
	var stream: AudioStream
	match path.get_extension().to_lower():
		"mp3": stream = AudioStreamMP3.load_from_file(path)
		"ogg": stream = AudioStreamOggVorbis.load_from_file(path)
		"wav": stream = AudioStreamWAV.load_from_file(path)
	if stream == null or absf(stream.get_length()-float(t.duration))>2.0:
		message = "Audio unreadable or duration differs from chart"
		return
	player.stream = stream
	audio_length = stream.get_length()
	t = t.duplicate()
	t.duration = minf(float(t.duration),audio_length)
	_set_chart(t,0.0)
	message = "Ready"

func _start_local() -> void:
	if chart.is_empty() or player.stream == null:
		return
	local_started = true
	player.play()
	player.stream_paused = InputBus.rider_music or not InputBus.sensors_ok

func _external_position(track: Dictionary) -> float:
	var position := float(track.get("position_ms",-1))
	var sampled := float(track.get("position_sampled_unix_ms",-1))
	if position < 0 or sampled < 0:
		return -1.0
	var elapsed := Time.get_unix_time_from_system()*1000.0-sampled
	if elapsed < -1000:
		return -1.0
	if bool(track.get("clock_running",false)):
		position += maxf(0.0,elapsed)*float(track.get("playback_speed",1.0))
	var duration := float(track.get("duration_ms",-1))
	return clampf(position/1000.0,0.0,duration/1000.0) if duration > 0 else maxf(0,position/1000.0)

func _sync_external() -> void:
	var track: Dictionary = Session.now_playing
	if track.is_empty():
		message = "Waiting for your music app (enable notification access)"
		media_snapshot = {}
		last_valid = false
		return
	var key := "%s|%s|%s|%s" % [track.get("package_name",""),track.get("media_id",""),track.get("title",""),track.get("artist","")]
	media_snapshot = track
	if key != media_key or (chart.is_empty() and float(track.get("duration_ms",-1)) > 0):
		if key != media_key and media_seen and not playlist and not chart.is_empty():
			_finish_song()
			return
		media_key = key
		media_seen = true
		var match_chart := BeatChart.matching(tracks,str(track.get("title","")),str(track.get("artist","")),float(track.get("duration_ms",-1))/1000.0)
		_set_chart(match_chart,maxf(0.0,_external_position(track)))
		if match_chart.is_empty():
			message = "No matching chart • " + str(track.get("title","")).left(50)
			return
	if chart.is_empty():
		message = "No matching chart • " + str(track.get("title","")).left(50)
	elif not bool(track.get("clock_running",false)):
		message = "Music paused or buffering"
		last_valid = false
	elif _external_position(track) < 0:
		message = "This music app has not exposed a playback position"
		last_valid = false

func _next_or_finish() -> void:
	if source == "external" and playlist:
		# The music app advances the playlist. Do not send an unsolicited Next command.
		message = "Track complete • waiting for next song"
		return
	if playlist and source == "local" and track_index+1 < local_tracks.size():
		track_index += 1
		chart = {}
		highway.chart = {}
		_prepare_local()
		if not chart.is_empty() and player.stream != null:
			intermission = 4.0
			message = "NEXT SONG IN 4s  ·  Center %d%%" % roundi(logic.resistance_center)
		return
	if playlist and source == "training":
		_set_chart(BeatChart.demo(),0.0)
		return
	_finish_song()

func _finish_song() -> void:
	player.stop()
	complete = true
	intermission = 0.0
	_update_stats()
	end_segment()

func _update_stats() -> void:
	stats["hits"] = logic.hits
	stats["misses"] = logic.misses
	stats["accuracy_pct"] = roundi(logic.accuracy()*100)
	stats["best_combo"] = logic.best_combo
	for kind in ["pulse","flow","charge"]:
		stats[kind+"_points"] = roundi(logic.type_points[kind])

func _display() -> void:
	highway.clock = clock
	highway.rpm = InputBus.cadence
	highway.resistance = InputBus.resistance
	highway.watts = InputBus.power
	highway.status = message
	highway.score = roundi(score())
	highway.queue_redraw()

