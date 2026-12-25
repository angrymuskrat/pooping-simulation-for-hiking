extends Control
const Evaluation=preload("res://evaluation.gd")
const Params=preload("res://parameters.gd")

signal picked(slope:float, yaw:float)
const Pose = preload("res://pose.gd")
const ORIGIN = Vector2(34,7)
const CELL = Vector2(13,6)
const MAX_SLOPE=Params.MAX_SLOPE_DEG
const ROWS=1+ceili(MAX_SLOPE/2.0)
const COLUMNS=25
const GRAPH_STEP=324.0/MAX_SLOPE
const LIGHT = Color("c4d2db")
const RED = Color("bd5359")
const MINT = Color("56e4bc")
const AMBER = Color("ffbf54")
var data = []
var curve = []
var key = []
var slope = 0
var yaw = 0
var limit = float(Params.HAND_BASE_N)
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
	if limit!=cap:
		for r in data+curve:
			if r.has("effort"): Evaluation.apply_limit(r,cap)
	limit=cap
	active=true
	queue_redraw()

func sample(a,b):
	var p=Pose.new(key[0],a,b,key[1],key[2],key[3],key[6] if key.size()>6 else 0)
	return Evaluation.new(key[4],key[5],limit,key[7],key[8],key[9]).evaluate(p)

static func row_angle(row:int) -> int:
	return mini(MAX_SLOPE,(ROWS-1-row)*2)

static func row_position(angle:float) -> float:
	return (MAX_SLOPE-angle) if angle>MAX_SLOPE-1 else ROWS-1-angle/2.0

# Cooperatively spend at most a few milliseconds per frame on the map.
# Changing the pose discards old cells before any more work is scheduled.
func _process(_delta):
	if not active: return
	var start=Time.get_ticks_usec()
	while Time.get_ticks_usec()-start<4000:
		if curve.size()<=MAX_SLOPE:
			curve.append(sample(curve.size(),yaw))
		elif data.size()<ROWS*COLUMNS:
			var i=data.size()
			var angle=row_angle(i/COLUMNS)
			var column=i%COLUMNS
			var mirror=COLUMNS-1-column
			if column==COLUMNS-1:
				data.append(data[i-column])
			elif column*15==fposmod(yaw,360):
				data.append(curve[angle])
			elif column>mirror and data[i-column+mirror].state in ["ok","limit"]:
				# Mirroring swaps limbs but preserves total hand effort.
				var cell={"effort":data[i-column+mirror].effort}
				Evaluation.apply_limit(cell,limit)
				data.append(cell)
			else:
				data.append(sample(angle,column*15))
		else:
			active=false
			break
	queue_redraw()

func _gui_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var cell=((event.position-ORIGIN)/CELL).floor()
		if cell.x>=0 and cell.x<COLUMNS and cell.y>=0 and cell.y<ROWS:
			picked.emit(row_angle(int(cell.y)),15*cell.x)
		elif event.position.y>=204 and event.position.y<=277:
			picked.emit(round(clampf((event.position.x-34)/GRAPH_STEP,0,MAX_SLOPE)),yaw)

func _get_tooltip(pos):
	var cell=((pos-ORIGIN)/CELL).floor()
	var i=int(cell.y*COLUMNS+cell.x)
	if cell.x<0 or cell.x>=COLUMNS or cell.y<0 or cell.y>=ROWS or i>=data.size(): return ""
	var result=data[i]
	var value="%.1f Н" % result.effort if result.state in ["ok","limit"] else {"invalid":result.get("reason","Поза недоступна"),"error":"Ошибка расчёта","edge":"Выход за край","slip":"Скольжение","both":"Край и скольжение"}[result.state]
	return "Уклон %d°   ·   Разворот %d°   ·   %s"%[row_angle(int(cell.y)),cell.x*15,value]

func caption(x,y,s,color=LIGHT):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)

func _draw():
	if key.is_empty(): return
	draw_rect(Rect2(ORIGIN,CELL*Vector2(COLUMNS,ROWS)),Color("344451"))
	for i in data.size():
		var r=data[i]
		var pos=ORIGIN+Vector2(i%COLUMNS,i/COLUMNS)*CELL
		var col=RED
		if r.state in ["ok","limit"]:
			col=Color("277f79") if r.effort<0.01 else MINT.lerp(AMBER,clampf(r.effort/limit,0,1))
		elif r.state=="invalid": col=Color("657381")
		elif r.state=="error": col=Color.MAGENTA
		draw_rect(Rect2(pos,CELL),col)
		if r.state=="limit":
			draw_line(pos+Vector2(2,CELL.y-1),pos+Vector2(10,1),Color("5b3632"),2)
	for j in 5:
		caption(30+j*78,168,str(j*90)+"°")
	for j in 5:
		var gx=ORIGIN.x+(j*6+0.5)*CELL.x
		draw_line(Vector2(gx,7),Vector2(gx,151),Color(1,1,1,0.22))
	for angle in [0,10,20,30,40,MAX_SLOPE]:
		var gy=ORIGIN.y+(row_position(angle)+0.5)*CELL.y
		caption(2,gy+5,str(angle)+"°")
		draw_line(Vector2(34,gy),Vector2(359,gy),Color(1,1,1,0.22))
	var cursor=ORIGIN+CELL*Vector2(0.5+yaw/15.0,0.5+row_position(slope))
	draw_circle(cursor,7,Color("11232c"))
	draw_arc(cursor,6,0,TAU,24,Color.WHITE,2.0,true)
	caption(0,194,"Усилие рук, Н    /    уклон",Color.WHITE)
	caption(242,194,"Лимит %d Н"%limit,AMBER)
	var peak=limit*1.12
	for r in curve:
		if r.state in ["ok","limit"]: peak=maxf(peak,r.effort*1.08)
	var y=271-limit*64/peak
	draw_rect(Rect2(34,205,324,66),Color("16212b"))
	draw_dashed_line(Vector2(34,y),Vector2(358,y),AMBER,1,5)
	caption(0,215,str(int(peak)))
	caption(15,274,"0")
	var last=null
	for i in curve.size():
		var r=curve[i]
		var x=34+i*GRAPH_STEP
		if r.state not in ["ok","limit"]:
			last=null
			draw_line(Vector2(x,268),Vector2(x,273),RED,4)
			continue
		var point=Vector2(x,271-64*r.effort/peak)
		if last!=null: draw_line(last,point,MINT,2.2,true)
		if i==slope: draw_circle(point,4,Color.WHITE)
		last=point
	for angle in [0,10,20,30,40,MAX_SLOPE]: caption(29+angle*GRAPH_STEP,291,str(angle)+"°")
