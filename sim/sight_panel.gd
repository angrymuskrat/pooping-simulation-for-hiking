extends Control

const GREEN="65edc7"
const AMBER="ffca68"
const DIM="b5c8d6"
const RED="ff8977"
const Sight=preload("res://sight.gd")
var host
var data={}
var observer=4
var eyes=false

func setup(lab):
	host=lab
	position=Vector2(1030,72)
	size=Vector2(410,680)
	hide()

func refresh():
	if visible:
		data=host.mountain.terrain.sample(host.pose,host.mode,host.sliders[1].value) if host.pose.issue=="" else {}
		queue_redraw()

func look():
	if data.is_empty(): return
	var camera=host.camera
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.environment.background_mode=Environment.BG_SKY
	host.mountain.profile(false)
	host.rig.visible=not eyes
	host.rig.show_guides(false)
	camera.fov=83 if eyes else 34
	if eyes:
		camera.position=host.pose.head
		camera.look_at(camera.position+Vector3.RIGHT)
	else:
		camera.position=data.eyes[observer]
		var point=host.pose.hip.lerp(host.pose.chest,0.42)
		var d=camera.position-point
		camera.look_at(point+Vector3.UP.cross(d).normalized()*d.length()*0.135)

func select(index):
	eyes=index<0
	if not eyes: observer=clampi(index,0,8)
	host.update_camera()
	queue_redraw()

func _gui_input(e):
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		if e.position.y<267: select(-1)
		elif e.position.y>275: select(int((e.position.x-117)/30))

func label_at(x,y,value,px=17,color="f1f6fa"):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(color))

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("142631"))
	label_at(18,36,"Вид и приватность",24)
	if data.is_empty():
		label_at(18,110,"Поза недоступна",22,AMBER)
		return
	label_at(18,80,"Панорама",21)
	label_at(290,80,"%.1f%%"%data.view,23,GREEN)
	for j in Sight.ROWS:
		for i in Sight.COLS:
			draw_rect(Rect2(19+i*29,98+j*20,26,17),Color(GREEN if data.windows[j][i] else "40596b"))
	label_at(18,222,"Открытые направления в секторе 120°",16,DIM)
	label_at(18,249,"Глазами туриста" if eyes else ("65 лучей на расстояние до 5 м" if host.show_mode.visible else "Нажмите на сетку для вида от первого лица"),16,GREEN)
	draw_line(Vector2(19,269),Vector2(389,269),Color("48606f"))
	label_at(18,308,"Приватность",21)
	label_at(290,308,"%.1f%%"%data.privacy,23,AMBER)
	label_at(18,343,"Видно хотя бы часть тела из %d точек из 9"%data.seen,16)
	for i in Sight.TRACK:
		var x=118+30*i
		label_at(x+6,383,str(i+1),17,AMBER if i==observer and not eyes else DIM)
		for j in Sight.PARTS.size():
			var y=395+j*28
			if i==0: label_at(18,y+18,Sight.PARTS[j],16,DIM)
			draw_rect(Rect2(x,y,25,23),Color(GREEN if data.masks[i][j] else RED))
		if i==observer and not eyes: draw_rect(Rect2(x-2,391,29,143),Color.WHITE,false,2)
	label_at(18,564,"■  Скрыто",16,GREEN)
	label_at(176,564,"■  Видно с тропы",16,RED)
	label_at(18,600,"Точка наблюдения %d из 9"%(observer+1) if host.show_mode.visible else "Выберите столбец для вида с тропы",17)
	label_at(18,628,"Тропа в 3,8 м ниже по склону",16,DIM)
	label_at(18,655,"Высота глаз прохожего 1,65 м" if host.show_mode.visible else "V  ·  вернуться к свободной камере",16,DIM)
