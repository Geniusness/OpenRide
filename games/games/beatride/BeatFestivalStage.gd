class_name BeatFestivalStage
extends RefCounted
## Original AI-generated architectural plate with live, inexpensive 2D effects.
const PLATE = preload("FantasyFestival.webp")
const MAIN := Rect2(688,256,549,256)
const LEFT := Rect2(240,364,291,178)
const RIGHT := Rect2(1391,364,289,178)
const FIXTURES := [Vector2(177,237),Vector2(289,263),Vector2(402,268),Vector2(569,246),Vector2(699,157),Vector2(815,107),Vector2(1105,107),Vector2(1223,157),Vector2(1351,246),Vector2(1518,268),Vector2(1630,263),Vector2(1743,237)]
var bins := PackedFloat32Array()
var bass := 0.0
var mids := 0.0
var high := 0.0
var pulse := 0.0
var energy := 0.0
var reduced := false
var last_clock := -1.0

func update(chart: Dictionary, clock: float) -> void:
	var bpm := clampf(float(chart.get("bpm",160.0)),40,240)
	var offset := float(chart.get("beat_offset",0.0))
	var phase := fposmod((clock-offset)*bpm/60.0,1.0)
	# Smooth, low contrast breathing rather than flashes or strobing.
	pulse = (1.0+cos(phase*TAU))*0.5
	if reduced:
		pulse *= 0.30
	var raw := BeatStageAudio.sample()
	if bins.size()!=raw.size():
		bins.resize(raw.size())
		bins.fill(0)
	var dt := clampf(clock-last_clock,0.0,0.12) if last_clock >= 0 else 0.0
	if clock < last_clock:
		bins.fill(0)
	last_clock = clock
	# Follow frequency content, with a gentle fallback on silent/external charts.
	var factor := 1.0-exp(-dt*12.0)
	for i in bins.size():
		bins[i] = lerpf(bins[i],raw[i],factor)
	bass = _average(0,4)
	mids = _average(4,10)
	high = _average(10,bins.size())
	energy = lerpf(energy,clampf(bass*0.62+mids*0.27+high*0.11,0,1),1.0-exp(-dt*2.5))

func _average(start: int, end: int) -> float:
	var total := 0.0
	var n := 0
	for i in range(start,mini(end,bins.size())):
		total += bins[i]
		n+=1
	return total/maxf(1,n)

func _beam(canvas: Node2D, source: Vector2, target: Vector2, width: float, c: Color, alpha: float) -> void:
	var normal := (target-source).normalized().orthogonal()
	# Nested translucent cones approximate volumetric light without a postprocess.
	for layer in (1 if reduced else 3):
		var w := width * (1.0-float(layer)*0.29)
		var a := alpha * (0.42+layer*0.11)
		canvas.draw_polygon(PackedVector2Array([source-normal*2,source+normal*2,target+normal*w,target-normal*w]),
			PackedColorArray([Color(c,a),Color(c,a),Color(c,a*0.12),Color(c,a*0.12)]))
	canvas.draw_line(source,target,Color(c,alpha*0.45),2.0,true)

func draw(canvas: Node2D, clock: float) -> void:
	canvas.draw_texture_rect(PLATE,Rect2(0,0,1920,1080),false)
	var visual_clock := clock * (0.27 if reduced else 1.0)
	# Slowly evolving color palette. Energy controls saturation and beam intensity,
	# while beat timing supplies smooth musical motion. No abrupt flashes.
	var hue := fposmod(0.53+visual_clock*0.014,1.0)
	var cyan := Color.from_hsv(hue,0.79,1.0)
	var pink := Color.from_hsv(fposmod(hue+0.25,1.0),0.84,1.0)
	var amber := Color.from_hsv(fposmod(hue+0.52,1.0),0.77,1.0)
	var drive := clampf(0.25+energy*0.56+pulse*0.19,0,1)
	var intensity := 0.28 if reduced else 1.0
	# Architectural washes: broad colored light over the stonework, preserving detail.
	for i in 12:
		var fixture: Vector2 = FIXTURES[i]
		var c := cyan.lerp(pink,float(i%4)/3.0)
		for layer in (2 if reduced else 4):
			var radius := 72.0-float(layer)*14.0
			canvas.draw_circle(fixture,radius,Color(c,(0.013+0.014*drive)*intensity))
		var angle := sin(visual_clock*0.60+i*0.65 + sin(visual_clock*0.16)*0.7) * (0.42 if reduced else 0.94)
		var target := fixture + Vector2(sin(angle)*620,-cos(angle)*620)
		_beam(canvas,fixture,target,70+38*mids,c,(0.13+drive*0.22)*intensity)
		canvas.draw_circle(fixture,8.0,Color(c,0.16*intensity))
		canvas.draw_circle(fixture,4.0,Color(c,0.64*intensity))
	# Main and side walls play a coordinated, audio-reactive generative show.
	_screen(canvas,MAIN,visual_clock,cyan,pink,amber,true,false)
	_screen(canvas,LEFT,visual_clock,cyan,pink,amber,false,false)
	_screen(canvas,RIGHT,visual_clock,pink,cyan,amber,false,true)
	# Mirror pairs of laser fans from stage sides aimed above, not into the HUD.
	if not reduced:
		for side in [-1,1]:
			var origin := Vector2(960+side*414,248)
			var sweep := sin(visual_clock*0.42+side*0.6)*0.27
			for j in 5:
				var angle: float = side*(0.28+j*0.15)+sweep
				var target := origin+Vector2(sin(angle),-cos(angle))*760.0
				var c := cyan.lerp(amber,float(j)/4.0)
				var alpha := 0.10+0.38*drive
				canvas.draw_line(origin,target,Color(c,alpha*0.19),8.0,true)
				canvas.draw_line(origin,target,Color(c,alpha*0.7),2.2,true)
	# Reflected color on the floor, beneath the note highway.
	for side in [-1,1]:
		var c := cyan if side<0 else pink
		canvas.draw_polygon(PackedVector2Array([Vector2(960+side*480,700),Vector2(960+side*640,700),Vector2(960+side*820,1040),Vector2(960+side*100,1040)]),
			PackedColorArray([Color(c,0.035+0.06*drive*intensity),Color(c,0.035),Color(c,0),Color(c,0)]))

func _screen(canvas: Node2D, rect: Rect2, clock: float, c: Color, d: Color, e: Color, central: bool, mirrored: bool) -> void:
	canvas.draw_rect(rect,Color("080b21"))
	var center := rect.get_center()
	var scale := rect.size.y*0.45
	var drive := clampf(bass*0.64+energy*0.22+pulse*0.18,0,1)*(0.52 if reduced else 1.0)
	var direction := -1.0 if mirrored else 1.0
	# A luminous, animated radial bloom with bent petals and inner spectrum bands.
	# The side panels share the choreography but are mirrored.
	for ring in (3 if reduced else 5):
		var radius := scale*(0.25+ring*0.15)
		var pts := PackedVector2Array()
		var outer := PackedVector2Array()
		var count := 32 if reduced else (72 if central else 48)
		for j in range(count+1):
			var a := TAU*float(j)/count
			var spectral := bins[j % maxi(1,bins.size())] if not bins.is_empty() else 0.0
			var shape := 0.76+0.14*sin(a*6+clock*direction*0.76+ring*0.7)+spectral*0.10+drive*0.08
			var theta := a+direction*clock*(0.10+ring*0.025)
			var v := Vector2(cos(theta)*(1.57 if central else 1.05),sin(theta))
			pts.append(center+v*radius*shape)
			outer.append(center+v*radius*(shape+0.075))
		var col := c.lerp(d,float(ring)/4.0)
		# Luminous bands use a broad soft outline instead of hundreds of polygons.
		canvas.draw_polyline(outer,Color(col,0.10+drive*0.12),10.0 if central else 6.0,true)
		canvas.draw_polyline(outer,Color(col,0.5+drive*0.31),4.0 if central else 2.4,true)
		canvas.draw_polyline(pts,Color(col,0.35+drive*0.2),1.4,true)
	# Two intertwining ribbons of light span the screen and respond to the actual bands.
	for band in (2 if reduced else 4):
		var points := PackedVector2Array()
		var count := 64
		for i in range(count+1):
			var u := float(i)/count
			var value := bins[mini(bins.size()-1,int(u*bins.size()))] if not bins.is_empty() else 0.0
			var x := rect.position.x+10+(rect.size.x-20)*u
			var envelope := sin(u*PI)
			var y := center.y + sin(u*TAU*(1.1+band*0.23)+clock*direction*1.25+band*PI*0.5)*envelope*scale*(0.20+0.4*drive+0.17*value)
			points.append(Vector2(x,y))
		var color := c.lerp(e,float(band)/3.0)
		canvas.draw_polyline(points,Color(color,0.11+drive*0.12),9.0 if central else 6.0,true)
		canvas.draw_polyline(points,Color(color,0.65+drive*0.22),2.0,true)
	# Encircling spectrum points on the main and side panels, with a luminous center.
	for i in 6:
		var r := scale*(0.20-i*0.022)*(0.8+drive*0.25)
		canvas.draw_circle(center,r,Color(c.lerp(e,float(i)/5),0.08+drive*0.03))
	for i in range(0,14 if reduced else 28):
		var a := float(i)*TAU/(14.0 if reduced else 28.0)+clock*0.15*direction
		var val := bins[i%bins.size()] if not bins.is_empty() else 0.0
		var p := center+Vector2(cos(a)*(1.95 if central else 1.23),sin(a))*scale*(0.72+val*0.14)
		canvas.draw_circle(p,1.8+val*2.5,Color(e,0.42+0.38*val))
	# Subtle LED pixel rows and frame, clipped by bounded geometry.
	for y in range(int(rect.position.y)+6,int(rect.end.y),9):
		canvas.draw_line(Vector2(rect.position.x,y),Vector2(rect.end.x,y),Color(0,0,0,0.10),1)
	canvas.draw_rect(rect,Color(c,0.34+0.22*drive),false,2)
