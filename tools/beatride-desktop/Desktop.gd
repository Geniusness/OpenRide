extends Node2D
## Desktop-only test harness around the shipping BeatRide chart/rules/highway.
## No networking, no Android bridge, no physical resistance commands.
var rules: BeatLogic
var rider := SimulatedRider.new()
var highway: BeatHighway
var player: AudioStreamPlayer
var chart: Dictionary = {}
var tracks: Array = []
var index := 0
var clock := 0.0
var state := "menu"
var library_path := ""
var local_mode := false
var is_playlist := false
var selected_theme := "fantasy"
var reduced_lighting := false
var selected_difficulty := "standard"
var selected_intensity := "steady"
var selected_strategy := "separate"
var center := 45.0
var spacing := 8.0
var selected_scoring := "hybrid"
var movement := 2
var profile := "tempo"
var branching := true
var total_score := 0
var total_hits := 0
var total_misses := 0
var totals_by_type := {"pulse":0,"flow":0,"charge":0}
var result_rows: Array[String] = []
var hud: Control
var menu_panel: PanelContainer
var menu_title: Label
var menu_hint: Label
var songs: OptionButton
var playlist_box: CheckButton
var auto_box: CheckButton
var start_button: Button
var source_label: Label
var score_label: Label
var effort_label: Label
var transport_label: Label
var auto_button: Button
var pause_button: Button
var file_picker: FileDialog
var status := ""
var ended := false
var intermission := 0.0

func _ready() -> void:
	# Geometry, chart interpretation and hit rules come from the real mini-game.
	highway = BeatHighway.new()
	highway.style = selected_theme
	add_child(highway)
	player = AudioStreamPlayer.new()
	player.bus = BeatStageAudio.setup("Master")
	add_child(player)
	player.finished.connect(func(): ended = true)
	_build_ui()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--beatride-library="):
			library_path = arg.trim_prefix("--beatride-library=")
	if library_path.is_empty():
		var beside := OS.get_environment("BEATRIDE_LIBRARY")
		if not beside.is_empty():
			library_path = beside
		else:
			library_path = ProjectSettings.globalize_path("res://").path_join("../music/library.json").simplify_path()
	_load_library(library_path)
	_show_menu()
	if "--beatride-smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_scene")
	elif "--beatride-audio-smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_audio")
	elif "--beatride-manual-smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_manual")
	elif "--beatride-stage-smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_stage")

func _label(text: String, size: int, color := Color("e5eefc")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color",color)
	return label

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size = Vector2(150,54)
	b.pressed.connect(action)
	b.focus_mode = Control.FOCUS_NONE
	return b

func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 25
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("17243b")
	normal.border_color = Color("344b66")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 15
	normal.content_margin_right = 15
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	for type in ["Button","OptionButton","CheckButton"]:
		theme.set_stylebox("normal",type,normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color("28445a")
		hover.border_color = Color("56e7d9")
		theme.set_stylebox("hover",type,hover)
		theme.set_stylebox("pressed",type,hover)
	var panel := normal.duplicate() as StyleBoxFlat
	panel.bg_color = Color("111a2b")
	panel.border_color = Color("465d75")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(18)
	panel.content_margin_left = 36
	panel.content_margin_right = 36
	panel.content_margin_top = 28
	panel.content_margin_bottom = 28
	theme.set_stylebox("panel","PanelContainer",panel)
	return theme

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.theme = _theme()
	layer.add_child(hud)
	# Top and bottom are outside the actual shared note highway.
	var top := HBoxContainer.new()
	top.position = Vector2(70,35)
	top.size = Vector2(1780,70)
	top.add_theme_constant_override("separation",24)
	hud.add_child(top)
	var brand := _label("BEATRIDE / DESKTOP 0.10",31,Color("56e7d9"))
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(brand)
	source_label = _label("SIMULATED RIDER",24,Color("a1b3ce"))
	top.add_child(source_label)
	pause_button = _button("Pause · P",_toggle_pause)
	top.add_child(pause_button)
	auto_button = _button("Auto · A",_toggle_auto)
	top.add_child(auto_button)
	top.add_child(_button("Menu · Esc",_show_menu))
	var bottom := HBoxContainer.new()
	bottom.position = Vector2(95,963)
	bottom.size = Vector2(1730,76)
	bottom.add_theme_constant_override("separation",35)
	hud.add_child(bottom)
	score_label = _label("SCORE  0",30,Color("56e7d9"))
	score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(score_label)
	effort_label = _label("0 RPM   ·   35%   ·   0 W",30)
	bottom.add_child(effort_label)
	transport_label = _label("1–5 lanes   ·   ↑ ↓ cadence",23,Color("a1b3ce"))
	bottom.add_child(transport_label)
	menu_panel = PanelContainer.new()
	menu_panel.position = Vector2(445,118)
	menu_panel.custom_minimum_size = Vector2(1030,0)
	hud.add_child(menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",11)
	menu_panel.add_child(column)
	menu_title = _label("Choose your ride",46)
	column.add_child(menu_title)
	menu_hint = _label("",23,Color("a1b3ce"))
	menu_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_hint.custom_minimum_size = Vector2(955,30)
	column.add_child(menu_hint)
	var picker_row := HBoxContainer.new()
	picker_row.add_theme_constant_override("separation",14)
	column.add_child(picker_row)
	songs = OptionButton.new()
	songs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	songs.custom_minimum_size = Vector2(0,58)
	songs.item_selected.connect(func(_i: int): _update_menu())
	picker_row.add_child(songs)
	picker_row.add_child(_button("Open library…",func(): file_picker.popup_centered_ratio(0.72)))
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation",70)
	column.add_child(toggles)
	playlist_box = CheckButton.new()
	playlist_box.text = "Continuous playlist"
	toggles.add_child(playlist_box)
	auto_box = CheckButton.new()
	auto_box.text = "Automatic rider (demo)"
	toggles.add_child(auto_box)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation",16)
	column.add_child(choices)
	_add_option(choices,"Visual theme",["Fantasy main stage","Neon festival","Retro arcade","Performance"],0,func(i): selected_theme = ["fantasy","festival","arcade","performance"][i]; highway.style=selected_theme; highway.queue_redraw())
	_add_option(choices,"Game difficulty",["Easy","Standard","Hard"],1,func(i): selected_difficulty = ["easy","standard","hard"][i])
	_add_option(choices,"Workout intensity",["Light","Steady","Strong"],1,func(i): selected_intensity = ["light","steady","strong"][i])
	var choices2 := HBoxContainer.new()
	choices2.add_theme_constant_override("separation",16)
	column.add_child(choices2)
	_add_option(choices2,"Difficulty mode",["Separate","Combined","Adaptive"],0,func(i): selected_strategy = ["separate","combined","adaptive"][i])
	_add_option(choices2,"Resistance center",["25%","35%","45%","55%"],2,func(i): center = [25.0,35.0,45.0,55.0][i])
	_add_option(choices2,"Stage lighting",["Normal","Reduced"],0,func(i): reduced_lighting=i==1; highway.reduced_effects=reduced_lighting; highway.queue_redraw())
	var choices3 := HBoxContainer.new()
	choices3.add_theme_constant_override("separation",16)
	column.add_child(choices3)
	_add_option(choices3,"Scoring mode",["Hybrid","Rhythm","Cadence","Power"],0,func(i): selected_scoring = ["hybrid","rhythm","cadence","power"][i])
	_add_option(choices3,"Lane spacing",["4%","6%","8%","10%"],2,func(i): spacing = [4.0,6.0,8.0,10.0][i])
	_add_option(choices3,"Route choice",["On","Off"],0,func(i): branching = i == 0)
	var choices4 := HBoxContainer.new()
	choices4.add_theme_constant_override("separation",16)
	column.add_child(choices4)
	_add_option(choices4,"Lane changes",["1 · Rare","2 · Relaxed","3 · Balanced","4 · Frequent","5 · Rapid"],1,func(i): movement = i+1)
	_add_option(choices4,"Resistance profile",["Tempo adaptive","Fixed"],0,func(i): profile = ["tempo","fixed"][i])
	start_button = _button("START RIDE  →",_start)
	start_button.add_theme_color_override("font_color",Color("56e7d9"))
	column.add_child(start_button)
	column.add_child(_label("Resistance [ ] or 1–5    ·    Cadence ↑ ↓ or + −    ·    Pause P    ·    Auto A",21,Color("a1b3ce")))
	file_picker = FileDialog.new()
	file_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_picker.access = FileDialog.ACCESS_FILESYSTEM
	file_picker.filters = PackedStringArray(["*.json ; BeatRide chart library"])
	file_picker.file_selected.connect(func(path: String): _load_library(path); _update_menu())
	add_child(file_picker)

func _add_option(parent: HBoxContainer, caption: String, items: Array, initial: int, action: Callable) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	col.add_child(_label(caption,21,Color("a1b3ce")))
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0,55)
	for item in items:
		option.add_item(str(item))
	option.select(initial)
	option.item_selected.connect(action)
	col.add_child(option)

func _load_library(path: String) -> void:
	library_path = path
	var lib := BeatChart.read_library(path)
	tracks = lib.tracks.filter(func(t): return not str(t.audio).is_empty())
	songs.clear()
	songs.add_item("Silent training circuit")
	for t in tracks:
		songs.add_item(str(t.title) + " — " + str(t.artist))
	songs.select(1 if not tracks.is_empty() else 0)
	status = "Loaded %d song(s). Audio stays in its original folder." % tracks.size() if not tracks.is_empty() else "No music library loaded. Try silent training or open a library.json."
	if not str(lib.error).is_empty() and FileAccess.file_exists(path):
		status = str(lib.error)

func _update_menu() -> void:
	playlist_box.disabled = songs.selected <= 0 or tracks.size() < 2
	menu_hint.text = status

func _show_menu() -> void:
	player.stop()
	player.stream = null
	player.stream_paused = false
	state = "menu"
	highway.status = "Desktop simulation"
	highway.chart = {}
	highway.rules = null
	highway.queue_redraw()
	menu_title.text = "Choose your ride"
	_update_menu()
	menu_panel.show()
	start_button.text = "START RIDE  →"
	pause_button.disabled = true
	auto_button.disabled = true
	source_label.text = "SIMULATED RIDER"
	score_label.text = "SCORE  0"
	effort_label.text = "0 RPM   ·   35%   ·   0 W"

func _start() -> void:
	total_score=0
	total_hits=0
	total_misses=0
	totals_by_type = {"pulse":0,"flow":0,"charge":0}
	result_rows.clear()
	local_mode = songs.selected > 0
	index = maxi(0,songs.selected-1)
	is_playlist = local_mode and playlist_box.button_pressed
	rider.automatic = auto_box.button_pressed
	if not _prepare_track():
		_update_menu()
		return
	menu_panel.hide()
	get_viewport().gui_release_focus()
	state = "playing"
	pause_button.disabled = false
	auto_button.disabled = false
	pause_button.text = "Pause · P"
	_refresh_auto()
	_start_audio()

func _open_stream(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"mp3": return AudioStreamMP3.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
	return null

func _prepare_track(preserve_input: bool = false) -> bool:
	player.stop()
	player.stream = null
	chart = tracks[index] if local_mode else BeatChart.demo()
	if local_mode:
		var stream := _open_stream(str(chart.audio))
		if stream == null or absf(stream.get_length()-float(chart.duration))>2.0:
			status = "Missing or mismatched audio: " + str(chart.audio).get_file()
			return false
		player.stream = stream
		chart = chart.duplicate()
		chart.duration = minf(float(chart.duration),stream.get_length())
	rules = BeatLogic.new()
	rules.configure(selected_difficulty,selected_strategy,selected_intensity,center,150.0,spacing,selected_scoring,branching,movement,profile)
	rules.set_track(chart,0.0)
	if not preserve_input:
		rider.reset(rules)
	highway.chart = chart
	highway.rules = rules
	highway.stage = BeatFestivalStage.new()
	highway.style = selected_theme
	highway.reduced_effects = reduced_lighting
	clock = 0.0
	intermission = 0.0
	ended = false
	return true

func _start_audio() -> void:
	if local_mode:
		player.stream_paused = false
		player.play()

func _toggle_pause() -> void:
	if state == "playing":
		state = "paused"
		player.stream_paused = true
		pause_button.text = "Resume · P"
		highway.status = "PAUSED"
		highway.queue_redraw()
	elif state == "paused":
		state = "playing"
		player.stream_paused = false
		pause_button.text = "Pause · P"

func _toggle_auto() -> void:
	if state not in ["playing","paused"]:
		return
	rider.automatic = not rider.automatic
	_refresh_auto()

func _refresh_auto() -> void:
	source_label.text = "AUTO DEMO · SIMULATED" if rider.automatic else "KEYBOARD · SIMULATED"
	auto_button.text = "Manual · A" if rider.automatic else "Auto · A"

func _input(event: InputEvent) -> void:
	# Handle gameplay keys before Control focus/navigation can consume them.
	if not event is InputEventKey or not event.pressed or file_picker.visible:
		return
	if state not in ["playing","paused","results"]:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_show_menu()
		return
	if state not in ["playing","paused"]:
		return
	if not event.echo and event.keycode == KEY_P:
		get_viewport().set_input_as_handled()
		_toggle_pause()
	elif not event.echo and event.keycode == KEY_A:
		get_viewport().set_input_as_handled()
		_toggle_auto()
	elif state == "playing":
		var handled := true
		match event.keycode:
			KEY_BRACKETLEFT,KEY_LEFT: rider.automatic=false; rider.adjust_resistance(-1)
			KEY_BRACKETRIGHT,KEY_RIGHT: rider.automatic=false; rider.adjust_resistance(1)
			KEY_UP,KEY_EQUAL,KEY_KP_ADD: rider.automatic=false; rider.adjust_rpm(2)
			KEY_DOWN,KEY_MINUS,KEY_KP_SUBTRACT: rider.automatic=false; rider.adjust_rpm(-2)
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5: rider.automatic=false; rider.set_lane(rules,event.keycode-KEY_1)
			_: handled = false
		if handled:
			get_viewport().set_input_as_handled()
			_refresh_auto()

func _process(delta: float) -> void:
	if state != "playing":
		return
	if intermission>0.0:
		intermission = maxf(0.0,intermission-delta)
		rider.step(rules,delta)
		rules.select_lane(rider.resistance)
		highway.clock = 0.0
		highway.rpm = rider.rpm
		highway.resistance = rider.resistance
		highway.watts = rider.watts
		highway.status = "NEXT SONG IN %ds  ·  Center %d%%" % [ceili(intermission),roundi(rules.resistance_center)]
		highway.score = total_score
		highway.queue_redraw()
		score_label.text = "SCORE  %d" % total_score
		effort_label.text = "%d RPM   ·   %d%%   ·   %d W" % [roundi(rider.rpm),roundi(rider.resistance),roundi(rider.watts)]
		if intermission<=0.0:
			_start_audio()
		return
	if local_mode:
		var position := player.get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency()
		clock = maxf(clock,clampf(position,0.0,float(chart.duration))) if not ended else float(chart.duration)
	else:
		clock = minf(clock+delta,float(chart.duration))
	var previous_misses := rules.misses
	rider.advance_clock(rules,clock,delta)
	if rider.automatic and rules.misses > previous_misses:
		print("BeatRide demo miss at %.3fs | %s | lane %d | %.1f RPM | %.1f W | frame %.3fs" % [clock,rules.last_result,rules.lane+1,rider.rpm,rider.watts,delta])
	highway.rpm = rider.rpm
	highway.resistance = rider.resistance
	highway.watts = rider.watts
	highway.clock = clock
	highway.status = "Auto rider · following chart" if rider.automatic else "Choose a route · Hold the target"
	highway.score = total_score + roundi(rules.earned)
	highway.queue_redraw()
	score_label.text = "SCORE  %d" % highway.score
	effort_label.text = "%d RPM   ·   %d%%   ·   %d W" % [roundi(rider.rpm),roundi(rider.resistance),roundi(rider.watts)]
	if clock >= float(chart.duration)-0.001:
		_finish_track()

func _finish_track() -> void:
	total_score += roundi(rules.earned)
	total_hits += rules.hits
	total_misses += rules.misses
	for kind in totals_by_type:
		totals_by_type[kind] += roundi(rules.type_points[kind])
	result_rows.append("%s  ·  %d pts  ·  %d%%" % [str(chart.title).left(45),roundi(rules.earned),roundi(rules.accuracy()*100)])
	if is_playlist and index+1 < tracks.size():
		index+=1
		if _prepare_track(true):
			intermission = 4.0
			return
		result_rows.append(status)
	player.stop()
	state = "results"
	highway.status = "Ride complete"
	highway.queue_redraw()
	menu_title.text = "Ride complete"
	menu_hint.text = "%d points · %d hits · %d misses\nRhythm %d · Flow %d · Charge %d\n%s" % [total_score,total_hits,total_misses,totals_by_type.pulse,totals_by_type.flow,totals_by_type.charge,"\n".join(result_rows.slice(-5))]
	menu_panel.show()
	start_button.text = "RIDE AGAIN  →"
	pause_button.disabled = true
	auto_button.disabled = true

func _smoke_scene() -> void:
	# Headless focused UI, input, clock and transport smoke check.
	await get_tree().process_frame
	await get_tree().process_frame
	if menu_panel.position.y+menu_panel.size.y>1080 or menu_panel.position.x+menu_panel.size.x>1920:
		printerr("Desktop setup overflow: ",menu_panel.get_rect())
		get_tree().quit(1)
		return
	songs.select(0)
	auto_box.button_pressed = true
	_start()
	await get_tree().create_timer(3.6).timeout
	if state != "playing" or clock < 3.0 or rules.hits < 1:
		printerr("Desktop smoke failed: clock=",clock," hits=",rules.hits)
		get_tree().quit(1)
		return
	_toggle_pause()
	var paused_at := clock
	await get_tree().create_timer(.2).timeout
	if clock != paused_at or state != "paused":
		get_tree().quit(1)
		return
	_toggle_pause()
	_show_menu()
	print("Desktop scene: start, clock, autoplay hit, pause and menu passed")
	get_tree().quit()


func _smoke_audio() -> void:
	if tracks.size() < 2:
		printerr("Audio smoke needs at least two local songs.")
		get_tree().quit(1)
		return
	songs.select(1)
	auto_box.button_pressed = true
	playlist_box.button_pressed = true
	_start()
	await get_tree().create_timer(2.0).timeout
	if state != "playing" or not player.playing or clock < 1.0:
		printerr("Audio playback clock did not progress: ",clock," state=",state)
		get_tree().quit(1)
		return
	_toggle_pause()
	var at := clock
	await get_tree().create_timer(.25).timeout
	if clock != at or not player.stream_paused:
		printerr("Audio pause failed.")
		get_tree().quit(1)
		return
	_toggle_pause()
	_finish_track()
	await get_tree().create_timer(2.0).timeout
	if index!=1 or player.playing or clock!=0.0 or intermission<=0.0 or rules.earned!=0.0:
		printerr("Playlist intermission failed: ",intermission)
		get_tree().quit(1)
		return
	_toggle_pause()
	var left := intermission
	await get_tree().create_timer(0.25).timeout
	if intermission!=left:
		printerr("Intermission countdown ran while paused.")
		get_tree().quit(1)
		return
	_toggle_pause()
	await get_tree().create_timer(2.7).timeout
	if index != 1 or not player.playing or clock < .3:
		printerr("Playlist handoff failed.")
		get_tree().quit(1)
		return
	_show_menu()
	await get_tree().create_timer(.2).timeout
	print("Local audio scene: playback clock, pause/resume, playlist handoff passed")
	get_tree().quit()


func _smoke_manual() -> void:
	if tracks.is_empty():
		printerr("Manual smoke requires a local chart.")
		get_tree().quit(1)
		return
	songs.select(1)
	auto_box.button_pressed = false
	_start()
	if state != "playing":
		printerr("Manual smoke failed to start.")
		get_tree().quit(1)
		return
	# The first track targets 62 RPM while desktop manual defaults to 80 RPM.
	# Send real resistance-key events, leave cadence untouched.
	var target := int(rules.notes[0].lane)
	var diff := (target-2)*4
	for n in absi(diff):
		var press := InputEventKey.new()
		press.keycode = KEY_BRACKETLEFT if diff < 0 else KEY_BRACKETRIGHT
		press.pressed = true
		Input.parse_input_event(press)
		await get_tree().process_frame
		var release := press.duplicate() as InputEventKey
		release.pressed = false
		Input.parse_input_event(release)
	var deadline := Time.get_ticks_msec() + 8000
	while clock < float(rules.notes[0].t)+.12 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if rider.automatic or rider.rpm != 80.0 or rules.hits < 1 or rules.earned <= 0:
		printerr("Manual lane did not score: ",rules.hits," hits; ",rules.earned," points; RPM=",rider.rpm," resistance=",rider.resistance," lane=",rules.lane," target lane=",target," clock=",clock," first time=",rules.notes[0].t," index=",rules.index)
		_show_menu()
		await get_tree().create_timer(.2).timeout
		get_tree().quit(1)
		return
	print("Manual keyboard lane scored at unchanged 80 RPM: ", rules.earned, " points")
	_show_menu()
	await get_tree().create_timer(.2).timeout
	get_tree().quit()


func _smoke_stage() -> void:
	if tracks.is_empty():
		printerr("Stage smoke requires local audio.")
		get_tree().quit(1)
		return
	songs.select(1)
	selected_theme = "fantasy"
	auto_box.button_pressed = true
	_start()
	var peak := 0.0
	var count := 0
	for i in 20:
		await get_tree().create_timer(.2).timeout
		var bins := BeatStageAudio.sample()
		count = bins.size()
		for value in bins:
			peak = maxf(peak,value)
		highway.stage.update(chart,clock)
	if not rules or state != "playing" or clock < 2.5 or count != 14 or float(chart.get("bpm",0)) <= 0 or player.bus != BeatStageAudio.BUS:
		printerr("Stage setup failed: clock ",clock," bands ",count," BPM ",chart.get("bpm",0))
		get_tree().quit(1)
		return
	# The headless audio driver may emit silence; log measured magnitudes
	# separately rather than pretending a silent sample is a live spectrum.
	print("Stage setup passed: ",count," frequency bands, grid ",chart.bpm," BPM, peak ",peak)
	_show_menu()
	await get_tree().create_timer(.2).timeout
	get_tree().quit(0 if peak > 0.02 else 2)
