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
var reduced := false
var last_clock := -1.0

func update(chart: Dictionary, clock: float) -> void:
	var bpm := clampf(float(chart.get("bpm",160.0)),40,240)
	var offset := float(chart.get("beat_offset",0.0))
	var phase := fposmod((clock-offset)*bpm/60.0,1.0)
	# Smooth, low contrast breathing rather than flashes or strobing.
	pulse = pow(1.0-phase,2.2)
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

func _average(start: int, end: int) -> float:
	var total := 0.0
	var n := 0
	for i in range(start,mini(end,bins.size())):
		total += bins[i]
		n+=1
	return total/maxf(1,n)

func draw(canvas: Node2D, clock: float) -> void:
	canvas.draw_texture_rect(PLATE,Rect2(0,0,1920,1080),false)
	var visual_clock := clock * (0.35 if reduced else 1.0)
	var hue := fposmod(0.52+visual_clock*0.011,1.0)
	var cyan := Color.from_hsv(hue,0.78,1.0)
	var pink := Color.from_hsv(fposmod(hue+0.27,1.0),0.76,1.0)
	_screen(canvas,MAIN,visual_clock,cyan,pink,true)
	_screen(canvas,LEFT,visual_clock,cyan,pink,false)
	_screen(canvas,RIGHT,visual_clock,pink,cyan,false)
	# Aim from actual visible fixtures across the sky. The beams are subdued
	# gradients with no rapid white flashes, and reduced mode lowers contrast.
	for i in FIXTURES.size():
		var fixture: Vector2 = FIXTURES[i]
		var angle := sin(visual_clock*0.68+i*0.71) * (0.38 if reduced else 0.67)
		var target := fixture + Vector2(sin(angle)*380,-cos(angle)*380)
		var normal := (target-fixture).normalized().orthogonal()
		var c := cyan.lerp(pink,float(i%3)/2.0)
		var alpha := (0.036+0.045*bass+0.055*pulse)*(0.44 if reduced else 1.0)
		var width := 22.0+22.0*mids
		canvas.draw_polygon(PackedVector2Array([fixture-normal*2,fixture+normal*2,target+normal*width,target-normal*width]),
			PackedColorArray([Color(c,alpha),Color(c,alpha),Color(c,0.0),Color(c,0.0)]))
		canvas.draw_line(fixture,target,Color(c,alpha*0.62),1.5,true)
		canvas.draw_circle(fixture,5.0,Color(c,0.35+0.22*bass))
		canvas.draw_circle(fixture,2.6,Color(c,0.65))
	# A gentle reflected wash where the architecture meets the floor.
	canvas.draw_polygon(PackedVector2Array([Vector2(610,712),Vector2(1310,712),Vector2(1570,1000),Vector2(350,1000)]),
		PackedColorArray([Color(cyan,0.025+0.025*pulse),Color(pink,0.025+0.025*pulse),Color(pink,0),Color(cyan,0)]))

func _screen(canvas: Node2D, rect: Rect2, clock: float, c: Color, d: Color, central: bool) -> void:
	canvas.draw_rect(rect,Color("081225"))
	var drive := clampf(bass*0.75+pulse*0.35,0,1)*(0.50 if reduced else 1.0)
	var center := rect.get_center()
	var max_radius := rect.size.y*0.45
	# Concentric rotating geometry. The spectrum changes radii and colors.
	for ring in 6:
		var radius := max_radius*(0.22+float(ring)*0.14)*(0.91+0.08*drive)
		var pts := PackedVector2Array()
		var count := 24 if central else 12
		for j in range(count+1):
			var a := TAU*float(j)/count
			var wobble := 1.0+0.055*sin(a*6+clock*1.8+ring)*mids
			pts.append(center+Vector2(cos(a+clock*(0.08+ring*0.025)),sin(a+clock*(0.08+ring*0.025)))*radius*wobble)
		canvas.draw_polyline(pts,Color(c.lerp(d,float(ring)/5),0.3+0.26*drive),2.0 if central else 1.5,true)
	if not central:
		var n := maxi(1,bins.size())
		var gap := 3.0
		var bar_w := (rect.size.x-24.0)/n-gap
		for i in n:
			var value := bins[i] if i<bins.size() else 0.0
			var h := (8.0+value*rect.size.y*0.44+rect.size.y*0.08*pulse)
			var x := rect.position.x+12+i*(bar_w+gap)
			canvas.draw_rect(Rect2(x,rect.end.y-12-h,bar_w,h),Color(c.lerp(d,float(i)/n),0.72))
	else:
		var points := PackedVector2Array()
		for i in 72:
			var x := rect.position.x+14+(rect.size.x-28)*float(i)/71.0
			var y := center.y + sin(i*.29+clock*1.45)*(12.0+drive*25.0) + sin(i*.48-clock*2.12)*mids*17.0
			points.append(Vector2(x,y))
		canvas.draw_polyline(points,Color(d,0.7),3,true)
	# Delicate LED pixel rows for texture and a bounded border.
	for y in range(int(rect.position.y)+6,int(rect.end.y),9):
		canvas.draw_line(Vector2(rect.position.x,y),Vector2(rect.end.x,y),Color(0,0,0,0.14),1)
	canvas.draw_rect(rect,Color(c,0.26+0.12*drive),false,2)
