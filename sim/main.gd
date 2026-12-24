extends Node3D
const Pose = preload("res://pose.gd")
const Rig = preload("res://rig.gd")
const MODES = ["Без опоры","Дерево","Упор спереди","Упор сзади"]
const GREEN = "63edc7"
var camera = Camera3D.new()
var clean_view=false
var paper_lab
var lab_layer=CanvasLayer.new()
var outdoor_lights=[]
var pitch_floor=0.0
var mountain=preload("res://mountains.gd").new()
var ui = Control.new()
var mode = 2
var rendered_mode = 2
var orbit = 0.32
var pitch = 0.129
var zoom = 3.54
var sliders = []
var tabs = []
var values = []
var info = []
var reason
var rig
var pose
var marker
var locked = false
const Balance=preload("res://balance.gd")
const Chart=preload("res://stability_map.gd")
var chart
var soil
var support
var kin
var cap
var wet=true
var use_hands=true
var result={}
var moments
var search=preload("res://search_panel.gd").new()
var ranking=preload("res://ranking.gd").new()
var show_mode=preload("res://presentation.gd").new()
var pelvis=preload("res://pelvis.gd").new()
var pelvis_button
var sight=preload("res://sight_panel.gd").new()
var sight_button
var saved_projection
var flight=preload("res://flight_panel.gd").new()
var flight_button

func toggle_flight():
	if sight.visible: toggle_sight()
	if pelvis.visible: toggle_pelvis()
	flight.visible=not flight.visible
	flight_button.text="Карта   L" if flight.visible else "Траектории   L"
	flight.refresh()
	get_viewport().gui_release_focus()
	marker.queue_redraw()

func toggle_sight():
	if flight.visible: toggle_flight()
	if sight.visible:
		sight.hide()
		camera.fov=39
		camera.projection=saved_projection
		rig.show()
	else:
		if pelvis.visible: toggle_pelvis()
		saved_projection=camera.projection
		sight.show()
		sight.refresh()
	sight_button.text="Камера   V" if sight.visible else "Вид и тропа   V"
	get_viewport().gui_release_focus()
	update_camera()

func toggle_pelvis():
	if flight.visible: toggle_flight()
	if sight.visible: toggle_sight()
	pelvis.visible=not pelvis.visible
	pelvis_button.text="Карта   G" if pelvis.visible else "Таз и углы   G"
	get_viewport().gui_release_focus()

func panel(parent,pos,size,color):
	var bg = ColorRect.new()
	bg.color = Color(color)
	bg.position = pos
	bg.size = size
	parent.add_child(bg)
	return bg

func label(parent,pos,txt,px,color="eaf0f3"):
	var l = Label.new()
	l.text = txt
	l.position = pos
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",Color(color))
	parent.add_child(l)
	return l

func button(parent,pos,w,txt,cb):
	var b = Button.new()
	b.text = txt
	b.position = pos
	b.size = Vector2(w,43)
	b.add_theme_font_size_override("font_size",17)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func interface():
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var header = panel(ui,Vector2.ZERO,Vector2(1440,72),"151e27")
	label(header,Vector2(17,21),"Держись за берёзку",21)
	button(header,Vector2(253,14),119,"Бумага   B",switch_lab.bind(true)).modulate=Color(GREEN)
	for i in 4:
		tabs.append(button(header,Vector2(388+i*174,14),165,MODES[i],select.bind(i)))
	button(header,Vector2(1096,14),176,"Подбор позы   P",search.open).modulate=Color(GREEN)
	button(header,Vector2(1282,14),139,"Рейтинг   T",ranking.open).modulate=Color("ffbf63")
	var sidebar = panel(ui,Vector2(1030,72),Vector2(410,680),"202b35")
	info.append(label(sidebar,Vector2(22,12),"",23))
	reason=label(sidebar,Vector2(22,47),"",16,"c3d1db")
	label(sidebar,Vector2(22,83),"Карта устойчивости",21)
	label(sidebar,Vector2(274,90),"Уклон × азимут",14,"bbcbd4")
	chart=Chart.new()
	chart.position=Vector2(20,115)
	sidebar.add_child(chart)
	chart.picked.connect(pick)
	label(sidebar,Vector2(21,411),"■  Без рук",14,"68b7ae")
	label(sidebar,Vector2(106,411),"■  Опора",14,GREEN)
	label(sidebar,Vector2(183,411),"▨  Лимит",14,"ffbf54")
	label(sidebar,Vector2(263,411),"■  Срыв",14,"fa8181")
	label(sidebar,Vector2(333,411),"■  Нет",14,"97a8b8")
	panel(sidebar,Vector2(20,444),Vector2(370,1),"415261")
	label(sidebar,Vector2(22,455),"Минимум на руки",16,"b5c6d2")
	info.append(label(sidebar,Vector2(21,475),"",30,GREEN))
	info.append(label(sidebar,Vector2(207,487),"",16))
	for i in 3:
		label(sidebar,Vector2(22,529+30*i),["Стопы, Л / П","Нормаль / сдвиг","Отвес до края"][i],16,"b5c6d2")
		info.append(label(sidebar,Vector2(212,529+30*i),"",17))
	label(sidebar,Vector2(22,633),"База рук, Н",16)
	cap=SpinBox.new()
	cap.min_value=10
	cap.max_value=750
	cap.step=10
	cap.value=350
	cap.position=Vector2(164,626)
	cap.size=Vector2(112,38)
	sidebar.add_child(cap)
	cap.value_changed.connect(change)
	body_button=button(sidebar,Vector2(281,622),119,"",cycle_body)
	var controls=panel(ui,Vector2(20,674),Vector2(989,62),"15212bef")
	soil=button(controls,Vector2(11,9),204,"",toggle_soil)
	support=button(controls,Vector2(224,9),186,"",toggle_support)
	kin=label(controls,Vector2(430,18),"",16)
	var footer = panel(ui,Vector2(0,752),Vector2(1440,148),"151e27")
	for i in 5:
		var x = 33+282*i
		label(footer,Vector2(x,18),["Уклон","Разворот","Высота таза","Наклон корпуса","Таз вперёд"][i],18,"bdcbd3")
		values.append(label(footer,Vector2(x,48),"",27,GREEN))
		var slider = HSlider.new()
		slider.position = Vector2(x,98)
		slider.size = Vector2(247,26)
		slider.min_value = [0,0,36,-5,-12][i]
		slider.max_value = [30,360,68,55,12][i]
		slider.step = 1
		slider.value = [8,90,60,46,0][i]
		slider.value_changed.connect(change)
		footer.add_child(slider)
		sliders.append(slider)
	flight_button=button(ui,Vector2(21,85),271,"Траектории   L",toggle_flight)
	flight_button.modulate=Color("69dfff")
	ui.add_child(flight)
	flight.setup(self)
	sight_button=button(ui,Vector2(300,85),166,"Вид и тропа   V",toggle_sight)
	sight_button.modulate=Color("ffca68")
	ui.add_child(sight)
	sight.setup(self)
	pelvis_button=button(ui,Vector2(474,85),162,"Таз и углы   G",toggle_pelvis)
	pelvis_button.modulate=Color(GREEN)
	ui.add_child(pelvis)
	pelvis.setup(self)
	pelvis.position=Vector2(1030,72)
	button(ui,Vector2(644,85),187,"Презентация   F5",show_mode.start).modulate=Color(GREEN)
	button(ui,Vector2(839,85),169,"Камера   R",reset_view)
	var box=panel(ui,Vector2(21,140),Vector2(260,130),"172029df")
	label(box,Vector2(14,10),"Моменты, Н·м     Л / П",16,GREEN)
	moments=label(box,Vector2(14,40),"",17)
	marker = Control.new()
	marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(marker)
	marker.draw.connect(draw_marker)
	ui.add_child(search)
	search.setup(self)
	ui.add_child(ranking)
	ranking.setup(self)

var body=0
var body_button
func cycle_body():
	body=(body+1)%3
	change(0)

func parameters():
	return [mode,sliders[0].value,sliders[1].value,sliders[2].value,sliders[3].value,sliders[4].value,wet,cap.value,use_hands,body]

func apply_pose(i,v,hands):
	locked=true
	mode=i
	use_hands=hands
	for j in 4:
		sliders[j+1].value=v[j]
		tabs[j].modulate=Color(GREEN) if i==j else Color.WHITE
	locked=false
	change(0)

func pick(slope,yaw):
	locked=true
	sliders[0].value=slope
	sliders[1].value=yaw
	locked=false
	change(0)

func toggle_soil():
	wet=not wet
	change(0)

func toggle_support():
	use_hands=not use_hands
	change(0)

func calculate():
	var mu=0.30 if wet else 0.70
	soil.text="Мокро  ·  μ 0,30" if wet else "Сухо  ·  μ 0,70"
	support.disabled=mode==0
	support.text="Без опоры" if mode==0 else ("Руки  ·  вкл" if use_hands else "Руки  ·  выкл")
	var limit=cap.value*Pose.ARM[body]
	body_button.text=["База","М","Ж"][body]+" %.0f Н"%limit
	chart.configure([mode,sliders[2].value,sliders[3].value,sliders[4].value,mu,use_hands,body],sliders[0].value,sliders[1].value,limit)
	result=Balance.solve(pose,mode,mu,use_hands)
	var ok=result.state=="ok"
	var overload=ok and result.effort>limit
	info[0].modulate=Color(GREEN if ok and not overload else "ff9266")
	info[0].text={"ok":"Выше лимита" if overload else "Равновесие","edge":"Выход за край опоры","slip":"Не хватает сцепления","both":"Скольжение и край опоры","invalid":"Поза недоступна","error":"Расчёт не подтверждён"}[result.state]
	for i in range(1,6): info[i].text="—"
	info[2].text=""
	reason.text="Нет допустимого набора реакций"
	moments.text="Колени     —\nЛокти       —\nТазобедр.  —"
	if result.state=="error": reason.text="Численная ошибка решателя"
	if result.state=="invalid":
		reason.text=pose.issue+" · стоп-кадр"
		kin.text="Показан последний доступный кадр"
		return
	kin.text="Колени  %.0f° / %.0f°     ·     ЦМ  %.0f см     ·     Масса  %.1f кг"%[pose.knee_angle(0),pose.knee_angle(1),pose.com.y*100,pose.kg]
	info[5].text="%+.1f см"%(pose.margin*100)
	if not ok: return
	moments.text="Колени     %.1f / %.1f\nЛокти       %.1f / %.1f"%[result.knees[0],result.knees[1],result.elbows[0],result.elbows[1]]
	moments.text+="\nТазобедр.  %.1f / %.1f"%[result.hips[0],result.hips[1]]
	reason.text="Без нагрузки на руки" if result.effort<0.01 else ("Тяга за ствол" if mode==1 else "Давление на валун")
	if overload: reason.text+="  ·  нужно ещё %.1f Н"%(result.effort-limit)
	info[1].text="%.1f Н"%result.effort
	info[1].modulate=Color("ffbf54" if overload else GREEN)
	info[2].text="%.1f Н на руку"%(result.effort*0.5)
	info[3].text="%.0f / %.0f Н"%[result.feet[0].length(),result.feet[1].length()]
	info[4].text="%.0f / %.0f Н"%[result.normal,result.shear]

func arrow(point,force,color):
	if force.length()<0.1: return
	var start=camera.unproject_position(point)
	var end=camera.unproject_position(point+force.normalized()*clampf(force.length()*0.00055,0.11,0.36))
	var area=Rect2(16,123,993,550)
	if not area.has_point(start) or not area.has_point(end) or start.distance_to(end)<2: return
	var axis=(end-start).normalized()
	var tip=end-axis*13
	marker.draw_line(start,tip,color,4,true)
	marker.draw_colored_polygon(PackedVector2Array([end,tip+axis.orthogonal()*7,tip-axis.orthogonal()*7]),color)


func draw_marker():
	if sight.visible: return
	if flight.visible and not show_mode.visible:
		flight.overlay(marker)
		return
	if not pose or pose.issue!="": return
	if result.get("state")=="ok":
		for i in 2:
			arrow(result.positions[i],result.feet[i],Color(GREEN))
			arrow(pose.limbs[i][6],result.hands[i],Color("ffb050"))
	var a = camera.unproject_position(pose.com)
	var b = camera.unproject_position(pose.foot_point)
	if a.x>1050 or b.x>1050 or a.y<85 or b.y>747: return
	var gold = Color("ffce56")
	marker.draw_dashed_line(a,b,gold,2,7)
	marker.draw_circle(a,11,Color("26343d"))
	marker.draw_arc(a,10,0,TAU,32,gold,3,true)
	marker.draw_circle(a,3,gold)
	marker.draw_circle(b,5,gold)

func select(i):
	apply_pose(i,[sliders[1].value,Pose.PRESETS[i][0],Pose.PRESETS[i][1],0],true)

func change(_v):
	if locked: return
	for i in 5:
		values[i].text=str(int(sliders[i].value))+(" см" if i in [2,4] else "°")
	pose=Pose.new(mode,sliders[0].value,sliders[1].value,sliders[2].value,sliders[3].value,sliders[4].value,body)
	var ok=pose.issue==""
	if ok or not rig:
		if rig:
			rig.visible=false
			rig.queue_free()
		rendered_mode=mode
		rig=Rig.new()
		add_child(rig)
		rig.draw_pose(pose,mode)
	mountain.configure(pose,mode)
	pitch_floor=maxf(-0.09,deg_to_rad(sliders[0].value)-0.25)
	calculate()
	pelvis.queue_redraw()
	sight.refresh()
	flight.refresh()
	update_camera()

func update_camera():
	var elevation=maxf(pitch,pitch_floor) if camera.projection==Camera3D.PROJECTION_PERSPECTIVE else pitch
	var direction=Vector3(sin(orbit)*cos(elevation),sin(elevation),cos(orbit)*cos(elevation))
	var right=Vector3.UP.cross(direction).normalized()
	var target=Vector3([0,0.07,0.30,-0.36][rendered_mode],0.59 if clean_view else 0.52,0)
	if not clean_view: target+=right*zoom*0.16
	camera.position=target+direction*zoom
	camera.look_at(target)
	if rig: rig.show_guides(not clean_view)
	var profile=camera.projection==Camera3D.PROJECTION_ORTHOGONAL
	mountain.profile(profile)
	camera.environment.background_mode=Environment.BG_COLOR if profile else Environment.BG_SKY
	if sight.visible:
		camera.fov=39
		rig.show()
		sight.look()
	marker.queue_redraw()

func reset_view():
	if sight.visible: toggle_sight()
	orbit=0.32
	pitch=0.129
	zoom=3.54
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	update_camera()

func switch_lab(open):
	if sight.visible: toggle_sight()
	if paper_lab==null:
		paper_lab=preload("res://paper_lab.gd").new()
		lab_layer.add_child(paper_lab)
		paper_lab.setup(self)
		layout()
	get_viewport().gui_release_focus()
	mountain.visible=not open
	rig.visible=not open
	for light in outdoor_lights: light.visible=not open
	ui.visible=not open and not clean_view
	paper_lab.visible=open
	paper_lab.bench.visible=open
	if open:
		paper_lab.bench.camera.make_current()
		paper_lab.refresh()
	else:
		camera.make_current()
		update_camera()

func _unhandled_input(event):
	if ranking.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_T]:
			ranking.close()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_B and not search.visible:
		switch_lab(paper_lab==null or not paper_lab.visible)
		return
	if paper_lab!=null and paper_lab.visible:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			switch_lab(false)
		else: paper_lab.camera_input(event)
		return
	if search.visible:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE,KEY_P]:
			search.close()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_V and not clean_view:
			toggle_sight()
			return
		if sight.visible:
			if event.keycode in [KEY_LEFT,KEY_RIGHT]:
				sight.select(clampi(sight.observer+(1 if event.keycode==KEY_RIGHT else -1),0,8))
				return
			if event.keycode in [KEY_ESCAPE,KEY_H,KEY_F]: toggle_sight()
	if sight.visible and (event is InputEventMouseMotion or event is InputEventMouseButton): return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		orbit-=event.relative.x*0.009
		pitch=clampf(pitch+event.relative.y*0.007,-0.12,1.48)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(0.91 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.1),1.75,5)
	elif event is InputEventKey and event.pressed:
		if event.keycode==KEY_H and not event.echo:
			clean_view=not clean_view
			ui.visible=not clean_view
			get_viewport().gui_release_focus()
		if event.keycode==KEY_P and not event.echo and not clean_view: search.open()
		if event.keycode==KEY_G and not event.echo and not clean_view: toggle_pelvis()
		if event.keycode==KEY_L and not event.echo and not clean_view: toggle_flight()
		if event.keycode==KEY_T and not event.echo and not clean_view: ranking.open()
		if event.keycode>=KEY_1 and event.keycode<=KEY_4: select(event.keycode-KEY_1)
		if event.keycode==KEY_R: reset_view()
		if event.keycode==KEY_F:
			orbit=0
			pitch=0
			zoom=3.54
			camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	else: return
	camera.size=zoom*0.70
	update_camera()

func _ready():
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("adbec8")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("cadcfc")
	env.ambient_light_energy=0.68
	add_child(mountain)
	mountain.build(env)
	camera.environment=env
	camera.fov=39
	add_child(camera)
	var sun=DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees=Vector3(-37,-57,0)
	sun.light_color=Color("ffe2b5")
	sun.light_energy=1.42
	sun.directional_shadow_max_distance=12.0
	sun.shadow_blur=1.65
	sun.shadow_enabled=true
	sun.shadow_bias=0.08
	var rim=DirectionalLight3D.new()
	add_child(rim)
	rim.rotation_degrees=Vector3(-27,134,0)
	rim.light_color=Color("d4e7ff")
	rim.light_energy=0.48
	outdoor_lights=[sun,rim]
	lab_layer.layer=2
	add_child(lab_layer)
	var layer=CanvasLayer.new()
	add_child(layer)
	interface()
	ui.reparent(layer,false)
	lab_layer.add_child(show_mode)
	show_mode.setup(self)
	get_viewport().size_changed.connect(layout)
	layout()
	select(1)
	if "--show" in OS.get_cmdline_user_args(): show_mode.start()
	if "--ranking-shots" in OS.get_cmdline_user_args():
		ranking.open()
		while not ranking.run.done: await get_tree().process_frame
		var folder=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../build")
		for i in 3:
			ranking.switch_tab(i)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join("ranking%d.png"%i))
		get_tree().quit()
	if "--paper-shots" in OS.get_cmdline_user_args():
		switch_lab(true)
		var folder=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../build")
		for stage in ["paper","rupture"]:
			if stage=="rupture":
				paper_lab.press()
				while paper_lab.m.opening<1: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join(stage+".png"))
		get_tree().quit()
	if "--search-shot" in OS.get_cmdline_user_args():
		search.open()
		while search.running: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var folder=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../build")
		get_viewport().get_texture().get_image().save_png(folder.path_join("search.png"))
		get_tree().quit()
	if "--check" in OS.get_cmdline_user_args() or "--shots" in OS.get_cmdline_user_args():
		for i in 4:
			select(i)
			print(MODES[i]," ",pose.issue," ",pose.margin)
			if "--shots" in OS.get_cmdline_user_args():
				while chart.active: await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var folder = OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../build")
				get_viewport().get_texture().get_image().save_png(folder.path_join("pose%d.png"%i))
		get_tree().quit()

func layout():
	var size=get_viewport().get_visible_rect().size
	ui.position=(size-Vector2(1440,900))*0.5
	show_mode.position=ui.position
	if paper_lab: paper_lab.position=ui.position
	if marker: marker.position=-ui.position
