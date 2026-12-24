extends Control

signal picked(slope:float, yaw:float)
const B = preload("res://balance.gd")
const Pose = preload("res://pose.gd")
const ORIGIN = Vector2(34,7)
const CELL = Vector2(13,9)
const LIGHT = Color("c4d2db")
const RED = Color("bd5359")
const MINT = Color("56e4bc")
const AMBER = Color("ffbf54")
var data = []
var curve = []
var key = []
var slope = 0
var yaw = 0
var limit = 350.0
var active = false

func _ready():
	size=Vector2(374,299)
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

func configure(settings,angle,heading,cap):
	if key!=settings:
		key=settings
		data.clear()
		curve.clear()
	if heading!=yaw:
		curve.clear()
	slope=angle
	yaw=heading
	limit=cap
	active=true
	queue_redraw()

func sample(a,b):
	var p=Pose.new(key[0],a,b,key[1],key[2],key[3],key[6] if key.size()>6 else 0)
	return B.solve(p,key[0],key[4],key[5])

# Cooperatively spend at most a few milliseconds per frame on the map.
# Changing the pose discards old cells before any more work is scheduled.
func _process(_delta):
	if not active: return
	var start=Time.get_ticks_usec()
	while Time.get_ticks_usec()-start<4000:
		if curve.size()<31:
			curve.append(sample(curve.size(),yaw))
		elif data.size()<400:
			var i=data.size()
			data.append(sample((15-i/25)*2,(i%25)*15))
		else:
			active=false
			break
	queue_redraw()

func _gui_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var cell=((event.position-ORIGIN)/CELL).floor()
		if cell.x>=0 and cell.x<25 and cell.y>=0 and cell.y<16:
			picked.emit(30-2*cell.y,15*cell.x)
		elif event.position.y>=204 and event.position.y<=277:
			picked.emit(round(clampf((event.position.x-34)/10.8,0,30)),yaw)

func _get_tooltip(pos):
	var cell=((pos-ORIGIN)/CELL).floor()
	var i=int(cell.y*25+cell.x)
	if cell.x<0 or cell.x>=25 or cell.y<0 or cell.y>=16 or i>=data.size(): return ""
	var result=data[i]
	var value="%.1f Н" % result.effort if result.state=="ok" else {"invalid":"Поза недоступна","error":"Ошибка расчёта","edge":"Выход за край","slip":"Скольжение","both":"Край и скольжение"}[result.state]
	return "Уклон %d°   ·   Разворот %d°   ·   %s"%[30-cell.y*2,cell.x*15,value]

func caption(x,y,s,color=LIGHT):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)

func _draw():
	if key.is_empty(): return
	draw_rect(Rect2(ORIGIN,CELL*Vector2(25,16)),Color("344451"))
	for i in data.size():
		var r=data[i]
		var pos=ORIGIN+Vector2(i%25,i/25)*CELL
		var col=RED
		if r.state=="ok":
			col=Color("277f79") if r.effort<0.01 else MINT.lerp(AMBER,clampf(r.effort/limit,0,1))
		elif r.state=="invalid": col=Color("657381")
		elif r.state=="error": col=Color.MAGENTA
		draw_rect(Rect2(pos,CELL),col)
		if r.state=="ok" and r.effort>limit:
			draw_line(pos+Vector2(2,7),pos+Vector2(10,1),Color("5b3632"),2)
	for j in 4:
		caption(2,16+45*j,str(30-j*10)+"°")
	for j in 5:
		caption(30+j*78,168,str(j*90)+"°")
	for j in 5:
		var gx=ORIGIN.x+(j*6+0.5)*CELL.x
		draw_line(Vector2(gx,7),Vector2(gx,151),Color(1,1,1,0.22))
	for j in 4:
		var gy=ORIGIN.y+(j*5+0.5)*CELL.y
		draw_line(Vector2(34,gy),Vector2(359,gy),Color(1,1,1,0.22))
	var cursor=ORIGIN+CELL*Vector2(0.5+yaw/15.0,15.5-slope/2.0)
	draw_circle(cursor,7,Color("11232c"))
	draw_arc(cursor,6,0,TAU,24,Color.WHITE,2.0,true)
	caption(0,194,"Усилие рук, Н    /    уклон",Color.WHITE)
	caption(242,194,"Лимит %d Н"%limit,AMBER)
	var peak=limit*1.12
	for r in curve:
		if r.state=="ok": peak=maxf(peak,r.effort*1.08)
	var y=271-limit*64/peak
	draw_rect(Rect2(34,205,324,66),Color("16212b"))
	draw_dashed_line(Vector2(34,y),Vector2(358,y),AMBER,1,5)
	caption(0,215,str(int(peak)))
	caption(15,274,"0")
	var last=null
	for i in curve.size():
		var r=curve[i]
		var x=34+i*10.8
		if r.state!="ok":
			last=null
			draw_line(Vector2(x,268),Vector2(x,273),RED,4)
			continue
		var point=Vector2(x,271-64*r.effort/peak)
		if last!=null: draw_line(last,point,MINT,2.2,true)
		if i==slope: draw_circle(point,4,Color.WHITE)
		last=point
	for j in 4: caption(30+106*j,291,str(j*10)+"°")
