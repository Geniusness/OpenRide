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
	for i in 5:
		var lane_color := Color(palette[i+2])
		_quad(i,i+1,0.0,1.0,Color(lane_color,0.10 if rules == null or i != rules.lane else 0.30))
		draw_line(_p(i,0),_p(i,1),Color(lane_color,0.52),3)
		draw_line(_p(i+1,0),_p(i+1,1),Color(lane_color,0.52),3)
		draw_line(_p(i+0.06,1.0),_p(i+0.94,1.0),lane_color,7)
		for j in 7:
			var z := pow(fposmod(float(j)/7.0 + clock*0.12,1.0),1.8)
			draw_line(_p(i,z),_p(i+1,z),Color(lane_color,0.13),2)
		if rules:
			_label(_p(i+0.5,1.0)+Vector2(0,36), "%d%%" % int(rules.resistance_for_lane(i)),26,lane_color,true)
	if rules == null:
		return
	var notes: Array = rules.notes
	var trail := 3.6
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
		var lane_coord := float(note.lane)+0.5
		if hold > 0:
			var tail := clampf(1.0-(ahead+hold)/trail,0,1)
			_quad(lane_coord-0.24,lane_coord+0.24,tail,z,Color(c,0.55))
		var center := _p(lane_coord,z)
		var width := lerpf(18,76,z)
		var height := lerpf(4,13,z) if fantasy else lerpf(5,17,z)
		var poly := PackedVector2Array([center+Vector2(-width,0),center+Vector2(-width*0.7,-height),center+Vector2(width*0.7,-height),center+Vector2(width,0),center+Vector2(width*0.7,height),center+Vector2(-width*0.7,height)])
		draw_colored_polygon(poly,Color(c,0.92))
		draw_polyline(PackedVector2Array([poly[0],poly[1],poly[2],poly[3],poly[4],poly[5],poly[0]]),Color.WHITE,2,true)
		if z > 0.55:
			_label(center+Vector2(0,6),"P" if kind == "pulse" else ("%d" % int(rules.target_rpm(note)) if kind == "flow" else "%dW" % ceili(rules.charge_target(note))),int(lerpf(15,23,z)),ink,true)
	var position := _p(rules.lane+0.5,1)
	draw_arc(position,42,0,TAU,48,Color(accent,0.28),14,true)
	draw_arc(position,35,0,TAU,48,accent,5,true)
	draw_circle(position,20,Color(accent,0.9))
	if fantasy:
		var title_y := 145.0
		var left_x := 96.0
		var right_x := 1510.0
		var stat_y := 660.0
		# HUD floats over the side floor, not the LED display surfaces.
		draw_rect(Rect2(68,625,345,224),Color(0.015,0.025,0.06,0.78))
		draw_rect(Rect2(1478,625,370,154),Color(0.015,0.025,0.06,0.78))
		draw_rect(Rect2(550,111,820,88),Color(0.015,0.025,0.06,0.63))
		_label(Vector2(960,title_y),str(chart.get("title","BeatRide")).left(55),32,Color.WHITE,true)
		_label(Vector2(960,title_y+39),status.left(100),23,accent,true)
		_label(Vector2(left_x,stat_y),"COMBO",21,Color("a4b3c8"))
		_label(Vector2(left_x,stat_y+48),"×%d" % rules.combo,48,Color.WHITE)
		_label(Vector2(left_x,stat_y+81),rules.last_result,23,accent)
		if rules.index < notes.size():
			var next: Dictionary = notes[rules.index]
			_label(Vector2(left_x,stat_y+113),"NEXT LANE  %d" % (int(next.lane)+1),22,Color(palette[int(next.lane)+2]))
			_label(Vector2(left_x,stat_y+143),rules.challenge_text(next),21,Color("a4b3c8"))
			if rules.index > 0 and int(notes[rules.index-1].lane) != int(next.lane) and float(next.t) > clock:
				var ready := rules.lane == int(next.lane)
				_label(Vector2(left_x,stat_y+173),"%s  %.1fs" % ["LANE READY" if ready else "CHANGE NOW",float(next.t)-clock],22,Color(palette[int(next.lane)+2]))
		_label(Vector2(right_x,stat_y),"ACCURACY",21,Color("a4b3c8"))
		_label(Vector2(right_x,stat_y+48),"%d%%" % roundi(rules.accuracy()*100),48,Color.WHITE)
		_label(Vector2(right_x,stat_y+81),"P %d  /  F %d  /  C %d" % [int(rules.type_points.pulse),int(rules.type_points.flow),int(rules.type_points.charge)],19,accent)
	else:
		_label(Vector2(960,154),str(chart.get("title","BeatRide")).left(55),32,Color.WHITE,true)
		_label(Vector2(960,196),status.left(100),25,accent,true)
		_label(Vector2(230,285),"COMBO",21,Color("a4b3c8"))
		_label(Vector2(230,344),"×%d" % rules.combo,58,Color.WHITE)
		_label(Vector2(230,385),rules.last_result,25,accent)
		if rules.index < notes.size():
			var next: Dictionary = notes[rules.index]
			_label(Vector2(230,440),"NEXT LANE  %d" % (int(next.lane)+1),24,Color(palette[int(next.lane)+2]))
			_label(Vector2(230,475),rules.challenge_text(next),22,Color("a4b3c8"))
			if rules.index > 0 and int(notes[rules.index-1].lane) != int(next.lane) and float(next.t) > clock:
				var ready := rules.lane == int(next.lane)
				_label(Vector2(230,515),"%s  %.1fs" % ["LANE READY" if ready else "CHANGE NOW",float(next.t)-clock],24,Color(palette[int(next.lane)+2]))
		_label(Vector2(1510,285),"ACCURACY",21,Color("a4b3c8"))
		_label(Vector2(1510,344),"%d%%" % roundi(rules.accuracy()*100),54,Color.WHITE)
		_label(Vector2(1510,385),"P %d  /  F %d  /  C %d" % [int(rules.type_points.pulse),int(rules.type_points.flow),int(rules.type_points.charge)],19,accent)
	var total := maxf(1,float(chart.get("duration",1)))
	draw_rect(Rect2(520,914 if fantasy else 862,880,6),Color(accent,0.15))
	draw_rect(Rect2(520,914 if fantasy else 862,880*clampf(clock/total,0,1),6),accent)
	_label(Vector2(960,948 if fantasy else 906),"%02d:%02d  /  %02d:%02d" % [int(clock)/60,int(clock)%60,int(total)/60,int(total)%60],23,Color.WHITE,true)
