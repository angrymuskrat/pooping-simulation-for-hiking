extends Control

const Series=preload("res://series.gd")
const MINT="66efca"
const GOLD="ffca68"
const DIM="b5c8d6"
const RED="ff8977"
const BEAT=20.0
const CUES=[
	["Держись за берёзку","Как выбрать место для самого ответственного приседа в походе?"],
	["Контрольная группа","75 кг туриста, ноль килограммов рюкзака. Под ногами сухой грунт."],
	["Поднимаем склон","Меняем только уклон. Следим за силами под левой и правой стопой."],
	["Прошёл дождь","Та же поза, те же 24°. Сцепление падает с 0,70 до 0,30."],
	["А если развернуться?","Разворот меняет нагрузку на ноги. Коэффициент трения остаётся прежним."],
	["Камень спереди","Можно давить на валун. Потянуть его на себя нельзя."],
	["Камень сзади","Пробуем обратный упор поперёк склона. Сколько работы досталось рукам?"],
	["Берёза без разрешения на хват","Ставим туриста лицом вверх по склону. Руки пока не передают усилие."],
	["Теперь можно держаться","Включаем тягу, сохраняя позу. Оранжевые стрелки показывают реакцию опоры."],
	["Как присуждаются места","Сначала худший грунт, затем сумма успехов. При равенстве место делится."],
	["Контрольная серия","Для каждой техники выбираем лучший из пяти разворотов. Каждый квадрат — один уклон."],
	["Начинаем с конца","Успех засчитывается, если поза достижима, есть равновесие и руки укладываются в лимит."],
	["Победитель полевых испытаний","Считаем пройденные условия модели. Это не вероятность успеха в реальном походе."],
	["Держись за берёзку","Вопросы к диссертанту принимаются до следующего дождя."]
]
const RULES=9
const GRID=10
const REVEAL=11
const WINNER=12
const FINALE=13
const END=BEAT*len(CUES)
# mode, slope, yaw, height, lean, shift, wet, hands
const FIELD=[
	[0,8,0,60,46,8,false,false],
	[0,8,0,60,46,8,false,false],
	[0,24,0,60,46,8,false,false],
	[0,24,0,60,46,8,true,false],
	[0,24,90,60,46,8,true,false],
	[2,24,0,60,28,0,true,true],
	[3,16,90,40,10,8,true,true],
	[1,24,0,40,46,-8,true,false],
	[1,24,0,40,46,-8,true,true]
]
var host
var series
var saved
var time=0.0
var cue=-1
var paused=false
var last_params=[]
var window_mode
var anatomy=preload("res://pelvis.gd").new()
var flight=preload("res://flight_panel.gd").new()

func setup(lab):
	host=lab
	add_child(anatomy)
	anatomy.setup(host)
	anatomy.position=Vector2(1020,80)
	anatomy.scale=Vector2.ONE*0.92
	add_child(flight)
	flight.setup(host,true)
	flight.position=anatomy.position
	flight.scale=anatomy.scale
	size=Vector2(1440,900)
	hide()

func start():
	if visible or host.search.visible or host.ranking.visible: return
	get_viewport().gui_release_focus()
	window_mode=get_window().mode
	if DisplayServer.get_name()!="headless" and "--preview" not in OS.get_cmdline_user_args():
		get_window().mode=Window.MODE_FULLSCREEN
	saved=[host.parameters(),host.clean_view,host.orbit,host.pitch,host.zoom,host.camera.projection,host.camera.size,Input.mouse_mode]
	Input.mouse_mode=Input.MOUSE_MODE_HIDDEN
	host.ui.hide()
	host.marker.reparent(self,false)
	host.clean_view=false
	host.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	series=Series.new(350)
	paused=false
	last_params=[]
	show()
	seek(0)

func stop():
	host.camera.fov=39
	hide()
	if get_window().mode!=window_mode: get_window().mode=window_mode
	host.marker.reparent(host.ui,false)
	host.ui.move_child(host.marker,host.search.get_index())
	host.marker.show()
	cue=-1
	Input.mouse_mode=saved[7]
	host.clean_view=saved[1]
	host.ranking.apply(saved[0])
	host.orbit=saved[2]
	host.pitch=saved[3]
	host.zoom=saved[4]
	host.camera.projection=saved[5]
	host.camera.size=saved[6]
	host.ui.visible=not host.clean_view
	host.update_camera()
	series=null

func _input(e):
	var capture=visible
	if e is InputEventKey and e.pressed and not e.echo:
		if not visible:
			if e.keycode==KEY_F5:
				start()
				if visible: get_viewport().set_input_as_handled()
			return
		match e.keycode:
			KEY_ESCAPE,KEY_F5: stop()
			KEY_SPACE:
				if time>=END: seek(0)
				else: paused=not paused
			KEY_LEFT,KEY_PAGEUP: seek(maxi(0,cue-1)*BEAT)
			KEY_RIGHT,KEY_PAGEDOWN: seek((cue+1)*BEAT)
			KEY_HOME: seek(0)
			KEY_END: seek(REVEAL*BEAT)
			KEY_F11:
				get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		queue_redraw()
	if capture: get_viewport().set_input_as_handled()

func _process(dt):
	if not visible or paused: return
	if not series.done: series.tick(8500)
	if cue>=RULES and not series.done:
		queue_redraw()
		return
	if time<END: seek(time+dt)

func seek(seconds):
	time=clampf(seconds,0,END)
	var next=mini(int(time/BEAT),CUES.size()-1)
	var local=time-next*BEAT
	flight.visible=next==4 and local>=8
	host.camera.fov=39
	anatomy.visible=next==8 and local>=9
	if anatomy.visible and cue!=next: anatomy.queue_redraw()
	if cue!=next:
		cue=next
		host.marker.visible=cue in [1,2,3,4,5,6,7,8,FINALE]
	var p=FIELD[mini(cue,8)].duplicate()
	if cue==2: p[1]=8+roundi(16*smoothstep(1,15,local))
	if cue==4: p[2]=45*mini(4,int(local/1.6))
	if flight.visible: p=[0,16,135,60,46,8,true,false]
	if cue>=RULES and cue<FINALE: p=FIELD[1]
	if cue==FINALE and series.done and not series.errors:
		var winner=series.poses[0]
		p=[winner.mode,24]+winner.v+[true,true]
	if p!=last_params:
		host.locked=true
		host.sliders[0].value=p[1]
		host.wet=p[6]
		host.body=0
		host.cap.value=350
		host.apply_pose(p[0],p.slice(2,6),p[7])
		last_params=p
	host.clean_view=cue==0 or (cue>=RULES and cue<FINALE)
	host.orbit=0.35*sin(time*0.105)
	host.pitch=0.21+0.07*cos(time*0.14)
	host.zoom=3.48+0.28*cos(time*0.12)
	if cue==4: host.marker.visible=not flight.visible
	if flight.visible:
		host.orbit=0.82
		host.pitch=0.53
		host.zoom=3.65
		var profile=int(local>=14)
		if flight.cargo.is_empty() or flight.profile!=profile:
			flight.trial=5
			flight.choose(profile)
		flight.clock=fmod(local-8,6)
		flight.queue_redraw()
	host.update_camera()
	if flight.visible: host.rig.show_guides(false)
	queue_redraw()

func box(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),Color(c))

func text_at(x,y,s,px,c="f1f6fa",width=1340):
	var font=ThemeDB.fallback_font
	while px>13 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width: px-=1
	draw_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(c))

func metric(i,key,value,color=MINT):
	var y=225+i*112
	text_at(1054,y,key,20,DIM)
	text_at(1054,y+50,value,37,color,340)

func instrument():
	box(1020,98,392,588,"10212af5")
	text_at(1054,155,Series.TECHNIQUES[host.mode].to_upper(),22,GOLD)
	metric(0,"Уклон / разворот","%d°   /   %d°"%[last_params[1],last_params[2]])
	metric(1,"Грунт","Мокрый" if host.wet else "Сухой")
	metric(2,"Силы под стопами, Л / П" if cue<5 else "Усилие обеих рук",host.info[3 if cue<5 else 1].text)
	metric(3,"Результат",host.info[0].text,MINT if host.result.state=="ok" and host.result.effort<=350 else RED)

func revealed(i:int,local:float) -> bool:
	if cue==GRID: return true
	return Series.place(series.poses,i)!=1 or (cue==WINNER and local>=3)

func board(local):
	box(0,0,1440,720,"0a1926eb")
	if not series.done or series.errors:
		text_at(100,380,"Ошибка расчёта" if series.errors else "Расчёт   %d / %d"%[series.checks,series.total],48)
		return
	if cue==WINNER and local>=10:
		for col in 2:
			var book=series.rankings[1+col]
			var x=44+col*692
			var tint=MINT if col==0 else GOLD
			text_at(x+18,143,["Мужской профиль","Женский профиль"][col],32,tint)
			text_at(x+20,191,"Место и техника",20,DIM)
			text_at(x+387,191,"Успехи      Струя",19,DIM)
			for i in 4:
				var r=book.poses[i]
				var y=211+i*100
				box(x,y,657,90,"254143" if i==0 else "1b303e")
				text_at(x+20,y+55,str(Series.place(book.poses,i)),32,tint)
				text_at(x+73,y+38,Series.TECHNIQUES[r.mode],25)
				text_at(x+73,y+69,"%s   ·   %d°"%[Series.SITES[r.mode],r.v[0]],18,DIM)
				text_at(x+387,y+54,"%d/32"%r.successes,22)
				text_at(x+475,y+54,"%.1f%%"%r.jet if r.common else "—",21)
		var angles=[]
		for profile in [1,2]:
			for row in series.rankings[profile].poses:
				if row.mode==1: angles.append(row.v[2])
		text_at(62,667,"У берёзы наклон корпуса составил %d° и %d°. Струя — доля проб с попаданием на обувь."%angles,23,DIM)
		return
	if cue==RULES:
		for i in 3:
			var y=212+156*i
			text_at(118,y,["20","28","1 920"][i],68,MINT)
			text_at(418,y,["сочетаний опоры и направления","вариантов приседа на каждое сочетание","проверок на профиль"][i],39)
		text_at(118,645,"0–30°   /   шаг 2°     •     сухой и мокрый грунт     •     лимит рук 350 Н",27,GOLD)
		return
	var grid=cue==GRID
	text_at(76,136,"МОКРЫЙ ГРУНТ    /    ОТ 0° ДО 30°" if grid else "ИТОГОВЫЙ РЕЙТИНГ    /    ЧЕТЫРЕ ТЕХНИКИ",24,DIM)
	text_at(1130,136,"УСПЕХИ",21,DIM)
	for i in 4:
		var row=series.poses[i]
		var y=170+i*122
		var place=Series.place(series.poses,i)
		var gold=place==1 and not grid
		var color=GOLD if gold else MINT
		var opening=cue==WINNER and gold
		var shown=revealed(i,local)
		if grid:
			for item in series.poses:
				if item.mode==i: row=item
		box(76,y,1288,107,"37342a" if gold and shown else "1b303e")
		if not shown:
			if opening:
				text_at(112,y+71,"Первое место через  %d…"%ceili(3-local),40,GOLD)
				box(76,y+101,1288*(1-local/3),6,GOLD)
			else: text_at(112,y+68,"?         Результат закрыт",31,"8096a6")
			continue
		var progress=smoothstep(0,2.2,local-(3 if opening else 0)) if cue!=WINNER or opening else 1.0
		if opening:
			draw_rect(Rect2(76,y,1288,107),Color(GOLD),false,2+5*(1-progress))
		box(76,y,6,107,color)
		if not grid: text_at(108,y+72,str(place),52,color)
		text_at(185,y+47,Series.SITES[row.mode],29)
		text_at(185,y+81,Series.TECHNIQUES[row.mode]+"   ·   %d°"%row.v[0],20,DIM)
		if grid:
			for k in 16:
				box(565+32*k,y+34,26,38,("65e9c4" if row.stages[2].trials[16+k].state=="ok" else RED) if k<progress*16 else "395160")
		else:
			box(565,y+34,500,14,"405568")
			box(565,y+34,500*progress*row.successes/32.0,14,color)
			var data="Груз %.1f%%     Скат %.1f%%     Струя %.1f%%"%[row.risks[0],row.risks[1],row.jet]
			text_at(565,y+83,data,19,DIM,516)
		var score=row.stages[2].counts[1] if grid else row.successes
		text_at(1130,y+69,"%d / %d"%[roundi(score*progress),16 if grid else 32],39,color)
	text_at(80,696,"Зелёный — успех     •     Красный — отказ" if grid else "При равном результате на худшем грунте и равной сумме успехов место делится.",20,DIM)

func _draw():
	if not visible: return
	var local=time-cue*BEAT
	if cue>=RULES and cue<=WINNER: board(local)
	elif flight.visible:
		flight.overlay(self)
		box(212,154,289,47,"10212af0")
		text_at(227,186,flight.Flight.PROFILES[flight.profile]+" профиль",23,"55dfff")
	elif cue!=0 and not anatomy.visible: instrument()
	box(0,0,1440,68,"10202bf5")
	text_at(40,44,"ПОЛЕВАЯ МЕХАНИКА     /     %02d   ИЗ   %02d"%[cue+1,CUES.size()],21,MINT)
	text_at(672,44,"Пробел   пауза       ←  →   сцены       Esc   выход",18,DIM)
	text_at(1192,44,("ПАУЗА    " if paused else "")+"%02d:%02d  /  %02d:%02d"%[int(time)/60,int(time)%60,int(END)/60,int(END)%60],20,GOLD)
	var y=595 if cue==0 else 720
	box(0,y,1440,900-y,"0e1e29f5")
	box(40,y+26,6,54,GOLD if cue>=REVEAL else MINT)
	var title=CUES[cue][0]
	var caption=CUES[cue][1]
	if cue==WINNER and local>=10:
		title="Меняется ли победитель?"
		caption="М 175,6 см / 85,5 кг и Ж 162,8 см / 67,8 кг. Условные пределы рук 350 и 182 Н."
	if flight.visible:
		title="Удержался. А ботинки?"
		caption="Мокрый склон 16°, разворот 135°. Груз и струя летят одновременно. Красное кольцо означает контакт с обувью."
	if anatomy.visible:
		title="Что измеряли у людей?"
		caption="Внутренние углы взяты из исследования. По позе манекена нельзя предсказать время или комфорт."
	text_at(72,y+69,title,62 if cue==0 else 44)
	text_at(74,y+120,caption,26,DIM,1320)
	if cue==0: text_at(74,823,"4 техники     /     5 направлений     /     1 очень личный вопрос",25,MINT)
	if time>=END: text_at(74,878,"Показ завершён     •     Пробел — повторить     •     Esc — вернуться на склон",19,MINT)
	box(0,893,1440,7,"344a58")
	box(0,893,1440*time/END,7,MINT)
