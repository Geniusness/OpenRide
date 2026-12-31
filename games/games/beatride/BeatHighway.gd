class_name BeatHighway
extends Node2D
## Original perspective visualizer, designed for the existing 1920x1080 stage.
const LOOKS := {
	"fantasy": ["080a20", "442179", "00f5d4", "fa4bcb", "ffcc72", "77a6ff", "b583ff"],
	"festival": ["080a20", "442179", "00f5d4", "fa4bcb", "ffcc72", "77a6ff", "b583ff"],
	"arcade": ["200d32", "753362", "f6a33d", "ff69a8", "ffec8f", "54e7ed", "b385ff"],
	"performance": ["10171b", "293941", "a0e6c6", "92c2dc", "e9e7df", "aac9b2", "b2b5d4"],
}
var style := "festival"
var reduced_effects := false
var stage := BeatFestivalStage.new()
var chart: Dictionary = {}
var rules: BeatLogic
var clock := 0.0
var status := "Prepare to ride"
var score := 0
var track_no := 1
var rpm := 0.0
var resistance := 0.0
var watts := 0.0
var _font := ThemeDB.fallback_font

func _p(lane: float, z: float) -> Vector2:
	# Horizon wide enough for anticipation; fan follows the hit line instead of a fixed fretboard.
	return Vector2(960 + (lane - 2.5) * lerpf(60, 202, z), lerpf(535 if style == "fantasy" else 260, 845 if style == "fantasy" else 790, z))

func _quad(a: float, b: float, z1: float, z2: float, color: Color) -> void:
	if absf(z1-z2)<0.00001:
		return
	draw_colored_polygon(PackedVector2Array([_p(a,z1), _p(b,z1), _p(b,z2), _p(a,z2)]), color)

func _label(at: Vector2, value: String, size: int, color: Color, centered := false) -> void:
	var x := at.x - _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5 if centered else at.x
	draw_string(_font, Vector2(x,at.y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw() -> void:
	var palette: Array = LOOKS.get(style, LOOKS.festival)
	var ink := Color(palette[0])
	var accent := Color(palette[2])
	var fantasy := style == "fantasy"
	if fantasy:
		stage.reduced = reduced_effects
		stage.update(chart,clock)
		stage.draw(self,clock)
		# Dark translucent roadway keeps game notes readable over real scenery.
		_quad(0,5,0.0,1.0,Color(0.015,0.035,0.075,0.76))
	else:
		draw_rect(Rect2(-500,0,2920,1080), ink)
		# Layered horizon washes and stage pillars; no post-processing requirement.
		for i in 16:
			var h := 27.0
			draw_rect(Rect2(-500, 180 + i*h, 2920, h+1), ink.lerp(Color(palette[1]), sin(float(i)/16.0*PI)*0.46))
		if style != "performance":
			for i in 18:
				var x := 70.0 + i*106.0
				var height := 65.0 + 100.0 * absf(sin(i*4.23 + clock*0.8))
				draw_rect(Rect2(x,255-height,16,height), Color(accent,0.15))
			if style == "arcade":
				for i in 8:
					draw_line(Vector2(600+i*103,185), Vector2(600+i*103,220), Color(palette[4]), 3)
	# Layered dark glass, polished insets and raised light rails. Draw in
	# perspective using inexpensive 2D primitives (no 3D postprocess on Bike+).
	_quad(-0.055,5.055,0.0,1.02,Color(0.009,0.015,0.026,0.92))
	for i in 5:
		var lane_color := Color(palette[i+2])
		var active := rules != null and i == rules.lane
		_quad(i+0.025,i+0.975,0.0,1.0,Color(0.022,0.035,0.055,0.84))
		# A soft colored wash in the reflective glass, darkest at the rider.
		for k in 10:
			var near_z := float(k)/10.0
			var far_z := float(k+1)/10.0
			var strength := (0.05+0.10*pow(1.0-near_z,2.0))*(2.1 if active else 1.0)
			_quad(i+0.045,i+0.955,near_z,far_z,Color(lane_color,strength))
		_quad(i+0.055,i+0.15,0.0,1.0,Color(lane_color,0.14 if active else 0.06))
		_quad(i+0.89,i+0.95,0.0,1.0,Color(1.0,1.0,1.0,0.055))
		# Recessed metallic grooves and narrow emissive strips.
		for edge: float in [float(i)+0.025,float(i)+0.975]:
			draw_line(_p(edge,0),_p(edge,1),Color(0.0,0.0,0.0,0.83),7,true)
			draw_line(_p(edge,0),_p(edge,1),Color(lane_color,0.22 if active else 0.13),5,true)
			draw_line(_p(edge,0),_p(edge,1),Color(lane_color,0.90 if active else 0.45),1.7,true)
		# Fixed perspective panels make the surface feel constructed; sweeping
		# accents remain subtle so the scoreable objects are unmistakable.
		for j in 9:
			var z := pow(float(j+1)/10.0,1.65)
			draw_line(_p(i+0.05,z),_p(i+0.95,z),Color(0.0,0.0,0.0,0.65),2.0)
			draw_line(_p(i+0.05,z+0.004),_p(i+0.95,z+0.004),Color(lane_color,0.10),1.0)
		if not reduced_effects:
			var sweep := fposmod(clock*0.16+float(i)*0.035,1.0)
			_quad(i+0.07,i+0.93,maxf(0.0,sweep-0.023),sweep,Color(lane_color,0.055 if not active else 0.14))
		# Beveled illuminated receiver across the front of each lane.
		_quad(i+0.045,i+0.955,0.965,1.0,Color(lane_color,0.22 if active else 0.12))
		draw_line(_p(i+0.065,1.0)+Vector2(0,4),_p(i+0.935,1.0)+Vector2(0,4),Color(0.0,0.0,0.0,0.9),10,true)
		draw_line(_p(i+0.065,1.0),_p(i+0.935,1.0),Color(lane_color,0.36),14 if active else 8,true)
		draw_line(_p(i+0.065,1.0),_p(i+0.935,1.0),lane_color,5,true)
		draw_line(_p(i+0.065,1.0)-Vector2(0,2),_p(i+0.935,1.0)-Vector2(0,2),lane_color.lightened(0.55),1.5,true)
		if rules:
			_label(_p(i+0.5,1.0)+Vector2(0,36), "%d%%" % int(rules.resistance_for_lane(i)),26,lane_color,true)
	if rules == null:
		return
	var notes: Array = rules.notes
	var trail := maxf(5.0,3.0+rules.lane_spacing*0.5)
	var end := rules.index
	while end < mini(notes.size(),rules.index+60) and float(notes[end].t)-clock <= trail:
		end += 1
	for j in range(end-1,rules.index-1,-1):
		var note: Dictionary = notes[j]
		var ahead := float(note.t) - clock
		var hold := float(note.hold)
		if ahead + hold < -rules.window:
			continue
		var z := clampf(1.0-ahead/trail,0,1)
		var kind := str(note.get("kind","pulse"))
		var c := Color(palette[int(note.lane)+2])
		if kind == "flow":
			c = Color("53e9ff")
		elif kind == "charge":
			c = Color("ffbd57")
		for option_lane in rules.route_lanes(note):
			var option_color := c
			if note.has("routes") and not rules.route_is_locked(note):
				var rank := rules.route_lanes(note).find(option_lane)
				option_color = [Color("4fe6bc"),Color("62c7ff"),Color("ffb457")][rank]
			if rules.route_is_locked(note) and int(option_lane)!=rules.locked_route:
				continue
			_draw_marker(note,int(option_lane),option_color,z,hold,ahead,trail,ink,fantasy,kind)
	var position := _p(rules.lane+0.5,1)
	# Rider reticle stays ABOVE the resistance labels and clear of their text.
	var cursor := position-Vector2(0,23)
	draw_arc(cursor,31,0,TAU,40,Color(accent,0.22),11,true)
	draw_arc(cursor,26,0,TAU,40,accent,4,true)
	draw_circle(cursor,11,Color(accent,0.95))
	# Time-based feedback: a short expanding ring and bounded deterministic sparks,
	# generated from the last judged event rather than a render-frame counter.
	var age := clock-rules.last_judgment_time
	if rules.last_judgment_hit and age >= 0 and age < 0.45:
		var origin := _p(rules.last_judgment_lane+0.5,1)-Vector2(0,22)
		var color := _kind_color(rules.last_judgment_kind,accent)
		var life := 1.0-age/0.45
		if not reduced_effects:
			draw_arc(origin,26+age*116,0,TAU,40,Color(color,life*0.65),3,true)
			for j in 12:
				var angle := TAU*float(j)/12.0 + float(rules.hits%7)*0.33
				var dir := Vector2(cos(angle),sin(angle))
				var location := origin+dir*(15+age*(80+j*7))
				draw_line(location,location-dir*(12*life),Color(color,life*0.8),3,true)
		else:
			draw_arc(origin,33,0,TAU,40,Color(color,life*0.36),2,true)
	if fantasy:
		draw_rect(Rect2(530,111,860,44),Color(0.012,0.022,0.045,0.56))
		_label(Vector2(960,142),str(chart.get("title","BeatRide")).left(50),31,Color.WHITE,true)
		# Smaller translucent strips at the edges leave the stage and LED walls open.
		_hud(Vector2(86,637),Vector2(1510,637),notes,palette,accent,true)
	else:
		_label(Vector2(960,154),str(chart.get("title","BeatRide")).left(55),32,Color.WHITE,true)
		_label(Vector2(960,196),status.left(100),25,accent,true)
		_hud(Vector2(150,270),Vector2(1510,270),notes,palette,accent,false)
	if fantasy and ((not status.begins_with("Auto rider") and not status.begins_with("Choose a route")) or rules.index >= notes.size() or chart.is_empty()):
		_label(Vector2(960,182),status.left(80),22,accent,true)
	var total := maxf(1,float(chart.get("duration",1)))
	draw_rect(Rect2(520,914 if fantasy else 862,880,6),Color(accent,0.15))
	draw_rect(Rect2(520,914 if fantasy else 862,880*clampf(clock/total,0,1),6),accent)
	_label(Vector2(960,948 if fantasy else 906),"%02d:%02d  /  %02d:%02d" % [int(clock)/60,int(clock)%60,int(total)/60,int(total)%60],23,Color.WHITE,true)

func _kind_color(kind: String, fallback: Color) -> Color:
	match kind:
		"flow": return Color("53e9ff")
		"charge": return Color("ffbd57")
		_: return fallback

func _hud(left: Vector2, right: Vector2, notes: Array, palette: Array, accent: Color, fantasy: bool) -> void:
	var muted := Color("b7c5d9")
	if fantasy:
		draw_rect(Rect2(left-Vector2(17,24),Vector2(340,223)),Color(0.012,0.022,0.045,0.64))
		draw_rect(Rect2(right-Vector2(17,24),Vector2(325,191)),Color(0.012,0.022,0.045,0.64))
	_label(left,"COMBO",19,muted)
	_label(left+Vector2(0,43),"×%d" % rules.combo,41,Color.WHITE)
	_label(left+Vector2(134,35),rules.last_result,19,_kind_color(rules.last_judgment_kind,accent))
	if rules.index < notes.size():
		var next: Dictionary = notes[rules.index]
		var kind := str(next.get("kind","pulse"))
		var chosen := rules.selected_lane(next)
		var color := _kind_color(kind,Color(palette[chosen+2]))
		var phase := str(next.get("phase","")) if kind!="pulse" else ""
		var challenge := phase.to_upper() if not phase.is_empty() else ("RHYTHM" if kind=="pulse" else kind.to_upper())
		var ahead := float(next.t)-clock
		_label(left+Vector2(0,75),"%s  ·  %s" % [challenge,("CHOOSE ROUTE" if not rules.route_is_locked(next) else "LANE %d" % (chosen+1)) if next.has("routes") else "LANE %d" % (chosen+1)],24,color)
		var target := "%d%%" % roundi(rules.resistance_for_lane(chosen))
		var actual := "%d%% NOW" % roundi(resistance)
		if kind == "flow":
			target = "%d–%d RPM" % [roundi(rules.target_rpm(next)-rules.rpm_tolerance),roundi(rules.target_rpm(next)+rules.rpm_tolerance)]
			if phase=="recovery":
				target = "≥ %d RPM" % roundi(rules.target_rpm(next)-rules.rpm_tolerance)
			actual = "%d RPM NOW" % roundi(rpm)
		elif kind == "charge":
			target = "≥ %d W" % ceili(rules.charge_target(next,chosen))
			actual = "%d W NOW" % roundi(watts)
		_label(left+Vector2(0,113),target,34,Color.WHITE)
		_label(left+Vector2(0,141),actual,19,muted)
		if ahead > 0.0:
			var ready := rules.lane==chosen if rules.route_is_locked(next) else rules.lane in rules.route_lanes(next)
			_label(left+Vector2(0,173),"%s  %.1fs" % ["READY" if ready else "CHANGE LANE",ahead],22,color)
		elif float(next.hold) > 0.0:
			var progress := rules.active_fraction(next)
			draw_rect(Rect2(left+Vector2(0,157),Vector2(288,6)),Color(color,0.18))
			draw_rect(Rect2(left+Vector2(0,157),Vector2(288*progress,6)),color)
			_label(left+Vector2(0,188),"%ds LEFT  /  %d%% GOOD" % [ceili(maxf(0.0,float(next.t)+float(next.hold)-clock)),roundi(progress*100)],19,color)
	_label(right,"ACCURACY  ·  "+rules.scoring_mode.to_upper(),19,muted)
	_label(right+Vector2(0,43),"%d%%" % roundi(rules.accuracy()*100),42,Color.WHITE)
	for i in 3:
		var kind: String = ["pulse","flow","charge"][i]
		var label_color := _kind_color(kind,accent)
		_label(right+Vector2(0,77+i*31),"RHYTHM" if kind=="pulse" else kind.to_upper(),20,label_color)
		_label(right+Vector2(147,77+i*31),"%d" % roundi(rules.type_points[kind]),22,Color.WHITE)

func _draw_marker(note: Dictionary, chosen: int, c: Color, z: float, hold: float, ahead: float, trail: float, ink: Color, fantasy: bool, kind: String) -> void:
	var lane_coord := float(chosen)+0.5
	if hold > 0:
		var tail := clampf(1.0-(ahead+hold)/trail,0,1)
		_quad(lane_coord-0.33,lane_coord+0.33,tail,z,Color(0.0,0.0,0.0,0.66))
		_quad(lane_coord-0.28,lane_coord+0.28,tail,z,Color(c,0.22))
		_quad(lane_coord-0.19,lane_coord+0.19,tail,z,Color(c,0.40))
		_quad(lane_coord-0.075,lane_coord+0.075,tail,z,Color(c.lightened(0.5),0.36))
		draw_line(_p(lane_coord-0.28,tail),_p(lane_coord-0.28,z),Color(c,0.72),2,true)
		draw_line(_p(lane_coord+0.28,tail),_p(lane_coord+0.28,z),Color(c,0.72),2,true)
		# Full luminous checkpoint gems, not thin ticks. These are scoreable.
		for tick in note.get("ticks",[]):
			var tick_ahead := float(tick)-clock
			if tick_ahead>=0.0 and tick_ahead<=trail:
				var tick_z := 1.0-tick_ahead/trail
				var pos := _p(lane_coord,tick_z)
				var w := lerpf(8.0,44.0,tick_z)
				var h := lerpf(2.5,7.0,tick_z)
				var gem := PackedVector2Array([pos+Vector2(-w,0),pos+Vector2(-w*0.63,-h),pos+Vector2(w*0.63,-h),pos+Vector2(w,0),pos+Vector2(w*0.63,h),pos+Vector2(-w*0.63,h)])
				_draw_crystal(gem,pos,c,tick_z,0.55)

	if hold > 0.0 and ahead < -0.15:
		return
	var center := _p(lane_coord,z)
	var width := lerpf(16,70,z)
	var height := lerpf(3,9,z) if kind == "pulse" else (lerpf(5,18,z) if fantasy else lerpf(5,17,z))
	var poly := PackedVector2Array()
	# The three challenges differ by geometry as well as by color.
	match kind:
		"flow":
			poly = PackedVector2Array([center+Vector2(-width,-height),center+Vector2(width,-height),center+Vector2(width,height),center+Vector2(-width,height)])
		"charge":
			poly = PackedVector2Array([center+Vector2(-width,height),center+Vector2(0,-height*1.3),center+Vector2(width,height),center+Vector2(0,height*0.45)])
		_:
			poly = PackedVector2Array([center+Vector2(-width,0),center+Vector2(-width*0.62,-height),center+Vector2(width*0.62,-height),center+Vector2(width,0),center+Vector2(width*0.62,height),center+Vector2(-width*0.62,height)])
	if not reduced_effects:
		for glow in [1.22,1.10]:
			var outer := PackedVector2Array()
			for vertex in poly:
				outer.append(center+(vertex-center)*float(glow))
			draw_colored_polygon(outer,Color(c,0.13))
	_draw_crystal(poly,center,c,z,1.0)
	if note.has("routes") and not rules.route_is_locked(note) and kind!="pulse" and z>0.72:
		var name: String = ["RECOVERY","STANDARD","PUSH"][rules.route_lanes(note).find(chosen)]
		_label(center+Vector2(0,-height*1.5-10),"%s ×%s" % [name,str(rules.route_multiplier(note,chosen))],int(lerpf(12,20,z)),Color.WHITE,true)
	if z > 0.55 and kind != "pulse":
		var tag := ("%d RPM" % int(rules.target_rpm(note)) if kind == "flow" else "%d W" % ceili(rules.charge_target(note,chosen)))
		if kind == "charge":
			_label(center+Vector2(0,height+20),tag,int(lerpf(15,21,z)),Color("ffcf84"),true)
		else:
			_label(center+Vector2(0,6),tag,int(lerpf(14,20,z)),ink,true)

# Extruded crystal silhouettes, depth face, polished inset and specular edge.
func _draw_crystal(face: PackedVector2Array, center: Vector2, c: Color, z: float, depth_factor: float) -> void:
	var depth := lerpf(2.5,12.0,z)*depth_factor
	var shadow := PackedVector2Array()
	var extrusion := PackedVector2Array()
	var inset := PackedVector2Array()
	for v in face:
		shadow.append(center+(v-center)*1.08+Vector2(0,depth+3))
		extrusion.append(v+Vector2(0,depth))
		inset.append(center+(v-center)*0.70)
	draw_colored_polygon(shadow,Color(0.0,0.0,0.0,0.56))
	draw_colored_polygon(extrusion,c.darkened(0.65))
	for i in face.size():
		var next := (i+1)%face.size()
		if absf((face[next]-face[i]).cross(Vector2(0,depth)))>0.001:
			draw_colored_polygon(PackedVector2Array([face[i],face[next],extrusion[next],extrusion[i]]),c.darkened(0.36+0.17*float(i%2)))
	draw_colored_polygon(face,c.lightened(0.25))
	draw_colored_polygon(inset,c.darkened(0.18))
	for i in face.size():
		var next := (i+1)%face.size()
		draw_colored_polygon(PackedVector2Array([face[i],face[next],inset[next],inset[i]]),c.lightened(0.63 if face[i].y+face[next].y<center.y*2.0 else 0.10))
	var edge := face.duplicate()
	edge.append(face[0])
	draw_polyline(edge,Color(c.lightened(0.8),0.9),lerpf(0.6,1.8,z),true)
