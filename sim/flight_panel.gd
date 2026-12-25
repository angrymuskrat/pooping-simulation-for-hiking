extends Control

const Flight=preload("res://flight.gd")
const GOLD="ffbd4a"
const BLUE="55dfff"
const DIM="b5c8d6"
const RED="ff655d"
var host
var profile=0
var offset
var angle
var choices=[]
var selector
var cargo=[]
var stream=[]
var trial=4
var clock=0.0
var demo=false

func setup(lab,automatic=false):
	host=lab
	demo=automatic
	hide()
	position=Vector2(1030,72)
	size=Vector2(410,680)
	if demo: return
	for i in 3:
		choices.append(host.button(self,Vector2(15+i*130,59),122,["Мужской","Женский","Без струи"][i],choose.bind(i)))
	for i in 2:
		var s=HSlider.new()
		s.position=Vector2(22,155+i*65)
		s.size=Vector2(365,24)
		s.min_value=0 if i==0 else -30
		s.max_value=22 if i==0 else 85
		s.step=1
		add_child(s)
		s.value_changed.connect(func(_value): refresh())
		if i==0: offset=s
		else: angle=s
	selector=host.button(self,Vector2(91,262),229,"",restart)
	host.button(self,Vector2(17,262),66,"←",step_trial.bind(-1))
	host.button(self,Vector2(328,262),66,"→",step_trial.bind(1))
	choose(0)

func restart():
	clock=0.0
	queue_redraw()

func step_trial(delta):
	trial=posmod(trial+delta,9)
	selector.text="Проба %d / 9   ·   Повтор"%(trial+1)
	restart()

func choose(i):
	profile=i
	if not demo:
		for j in 3: choices[j].modulate=Color(BLUE) if i==j else Color.WHITE
		offset.editable=i!=2
		angle.editable=i!=2
		if i!=2:
			offset.set_value_no_signal(Flight.OFFSET[i])
			angle.set_value_no_signal(Flight.ANGLE[i])
		step_trial(0)
	refresh()

func refresh():
	if not visible: return
	cargo=[]
	stream=[]
	if host.pose and host.pose.issue=="":
		var f=Flight.new(host.pose,host.mode,host.weather)
		cargo=f.loads()
		if profile!=2:
			stream=f.jets(Flight.OFFSET[profile] if demo else offset.value,Flight.ANGLE[profile] if demo else angle.value)
	restart()

func _process(dt):
	if demo or not is_visible_in_tree() or host.ranking.visible or host.search.visible: return
	clock=fmod(clock+dt,5.6)
	queue_redraw()
	host.marker.queue_redraw()

func label_at(x,y,value,px=17,color="f1f6fa"):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(color))

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("142631"))
	label_at(18,37,"Траектории",25)
	if demo:
		label_at(19,95,Flight.PROFILES[profile]+" профиль",25,BLUE)
		label_at(19,138,"Условная модель   ·   проба %d / 9"%(trial+1),19,DIM)
		label_at(19,203,"●  Груз",24,GOLD)
		label_at(19,245,"●  Струя",24,BLUE)
	else:
		label_at(21,142,"Источник впереди таза     %d см"%offset.value if profile!=2 else "Струя выключена",17,DIM)
		label_at(21,207,"Угол от вертикали вниз     %d°"%angle.value if profile!=2 else "—",17,DIM)
	if cargo.is_empty():
		label_at(20,379,"Поза недоступна",22,RED)
		return
	var c=cargo[trial]
	var names=["Грунт","Левый ботинок","Правый ботинок","Опора"]
	label_at(19,345,"Груз    ·    "+names[c.hit],21,RED if c.shoe else GOLD)
	label_at(19,379,"Полёт %.2f с     ·     Скат %.0f см"%[c.air,c.distance*100],18)
	if stream:
		var j=stream[trial]
		label_at(19,423,"Струя    ·    "+names[j.hit],21,RED if j.shoe else BLUE)
	draw_line(Vector2(19,446),Vector2(389,446),Color("446074"))
	label_at(19,480,"Серия из 9 проб",20)
	label_at(19,515,"Груз на обуви",18,GOLD)
	label_at(335,515,"%d / 9"%Flight.count_hits(cargo),18)
	label_at(19,547,"Скат от 25 см",18,DIM)
	label_at(335,547,"%d / 9"%Flight.count_rolls(cargo),18)
	label_at(19,579,"Струя на обуви",18,BLUE)
	label_at(335,579,"%d / 9"%Flight.count_hits(stream) if stream else "—",18)
	label_at(19,620,"Условные пробы, без оценки частоты.",16,DIM)
	label_at(19,650,"В рейтинге используются базовые профили.",15,DIM)

func project(point):
	return host.camera.unproject_position(point)

func draw_path(canvas,t,seconds,tint,liquid):
	var pts=PackedVector2Array()
	for p in t.path:
		if host.camera.is_position_behind(p): return
		pts.append(project(p))
	var col=Color(tint)
	var end=pts[-1]
	canvas.draw_polyline(pts,Color("10202ab0"),7,true)
	canvas.draw_polyline(pts,col,3,true)
	canvas.draw_arc(end,12,0,TAU,32,Color(RED) if t.shoe else col,4,true)
	if liquid:
		for i in 14:
			var u=seconds-i*0.018
			if u>=0 and u<=t.air:
				canvas.draw_circle(project(Flight.at(t,u)),4,col)
	else:
		var pos=project(Flight.at(t,seconds))
		canvas.draw_circle(pos,13,Color("152330"))
		canvas.draw_circle(pos,10,col)
		canvas.draw_circle(pos-Vector2(3,3),3,Color.WHITE)

func overlay(canvas):
	if cargo.is_empty(): return
	var seconds=clock*0.25
	draw_path(canvas,cargo[trial],seconds,GOLD,false)
	if stream: draw_path(canvas,stream[trial],seconds,BLUE,true)
