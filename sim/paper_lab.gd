extends Control
const Model=preload("res://paper_model.gd")
const GREEN="63edc7"
const GREY="b7c8d6"
const CURVES=["63edc7","ffbf57","91c5ff"]
var m=Model.new()
var bench=preload("res://bench.gd").new()
var host
var state
var material_list
var sliders=[]
var values=[]
var action
var section
var graph
var margin_label
var margin_title
var mass
var best
var bars=[]
var amounts=[]
var badge
var tip
var force
var test_title

func setup(lab):
	host=lab
	size=Vector2(1440,900)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(bench)
	bench.build()
	var header=host.panel(self,Vector2.ZERO,Vector2(1440,72),"151e27")
	host.label(header,Vector2(30,16),"Держись за берёзку",26)
	host.button(header,Vector2(387,14),142,"Склон",host.switch_lab.bind(false))
	host.button(header,Vector2(539,14),142,"Бумага",func(): pass).modulate=Color(GREEN)
	host.panel(header,Vector2(541,65),Vector2(138,3),GREEN)
	state=host.label(header,Vector2(1130,19),"",22)
	section=host.button(self,Vector2(24,92),152,"Разрез",toggle_section)
	host.button(self,Vector2(189,92),184,"Новый образец",fresh)
	var tag=host.panel(self,Vector2(24,664),Vector2(470,63),"15212bea")
	test_title=host.label(tag,Vector2(16,6),"Прогиб в центре",15,GREY)
	tip=host.label(tag,Vector2(16,26),"",21)
	var info=host.panel(self,Vector2(24,146),Vector2(256,40),"15212bea")
	badge=host.label(info,Vector2(12,7),"",17)
	var side=host.panel(self,Vector2(1020,72),Vector2(420,680),"202b35")
	host.label(side,Vector2(24,15),"Нагрузка до разрыва",24)
	graph=Control.new()
	graph.position=Vector2(20,59)
	graph.size=Vector2(380,213)
	graph.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	graph.draw.connect(draw_chart)
	graph.gui_input.connect(chart_input)
	side.add_child(graph)
	host.panel(side,Vector2(22,278),Vector2(376,1),"455460")
	margin_title=host.label(side,Vector2(24,292),"Запас прочности",21)
	margin_label=host.label(side,Vector2(23,320),"",39)
	for i in 2:
		var y=392+i*42
		host.label(side,Vector2(24,y),["Нагрузка","Предел"][i],17,GREY)
		var bar=host.panel(side,Vector2(131,y+5),Vector2(176,14),"111c26")
		bars.append(host.panel(bar,Vector2.ZERO,Vector2(1,14),CURVES[i]))
		amounts.append(host.label(side,Vector2(321,y),"",17))
	host.panel(side,Vector2(22,479),Vector2(376,1),"455460")
	host.label(side,Vector2(24,498),"Масса комплекта",18,GREY)
	mass=host.label(side,Vector2(24,523),"",29)
	best=host.label(side,Vector2(24,577),"",17,GREEN)
	host.label(side,Vector2(24,618),"Условные материалы\nБез лабораторных измерений",16,GREY)
	var foot=host.panel(self,Vector2(0,752),Vector2(1440,148),"151e27")
	host.label(foot,Vector2(26,20),"Материал",18,GREY)
	material_list=OptionButton.new()
	material_list.position=Vector2(26,61)
	material_list.size=Vector2(207,53)
	material_list.add_theme_font_size_override("font_size",19)
	for item in Model.SAMPLES: material_list.add_item(item[0])
	material_list.item_selected.connect(select_material)
	foot.add_child(material_list)
	for i in 3:
		var x=266+288*i
		host.label(foot,Vector2(x,20),["Число листов","Намокание","Нагрузка"][i],18,GREY)
		values.append(host.label(foot,Vector2(x,50),"",26))
		var slider=HSlider.new()
		slider.position=Vector2(x,98)
		slider.size=Vector2(243,28)
		slider.min_value=[1,0,0][i]
		slider.max_value=[Model.MAX_COUNT,100,42][i]
		slider.step=[1,1,0.1][i]
		slider.value=[2,40,6][i]
		slider.value_changed.connect(adjust.bind(i))
		foot.add_child(slider)
		sliders.append(slider)
	action=host.button(foot,Vector2(1142,42),268,"До разрыва",press)
	action.size.y=66
	action.add_theme_font_size_override("font_size",22)
	var style=StyleBoxFlat.new()
	style.bg_color=Color(GREEN)
	style.set_corner_radius_all(7)
	action.add_theme_stylebox_override("normal",style)
	action.add_theme_color_override("font_color",Color("122833"))
	force=Control.new()
	force.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(force)
	force.draw.connect(draw_probe)
	refresh()

func toggle_section():
	bench.cut=not bench.cut
	section.text="Разрез" if bench.cut else "Целый стенд"
	refresh()

func select_material(index):
	if m.torn: m.fresh()
	m.running=false
	m.sample=index
	m.check_break()
	refresh()

func adjust(value,i):
	if m.torn:
		if i!=0: return
		m.fresh()
	if i==0:
		m.count=int(value)
		m.running=false
	elif i==1: m.set_wet=value/100.0
	else:
		m.load_n=value
		m.running=false
	m.check_break()
	refresh()

func fresh():
	m.fresh()
	refresh()

func press():
	m.press()
	refresh()

func _process(dt):
	if not visible: return
	if m.running or m.wet!=m.set_wet or (m.torn and m.opening<1):
		m.step(minf(dt,0.05))
		refresh()

func chart_input(e):
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and not m.torn:
		sliders[1].value=clampf((e.position.x-32)/3.3,0,100)

func refresh():
	var limit=m.limit()
	bench.update_model(m)
	state.text="●  Разрыв" if m.torn else ("●  Испытание" if m.running else "●  Лист цел")
	state.modulate=Color("ff836d" if m.torn else GREEN)
	action.text="Новый образец" if m.torn else ("Пауза" if m.running else "▶   До разрыва")
	badge.text="Листов  %d    ·    Вода  %d%%"%[m.count,roundi(m.wet*100)]
	test_title.text="В момент разрыва" if m.torn else "Прогиб в центре"
	tip.text="%.1f мм     ·     %.2f Н     ·     %d%% намокания"%[m.deflection(),m.load_n,roundi(m.wet*100)]
	margin_title.text="Разрыв при нагрузке" if m.torn else "Запас прочности"
	margin_label.text=("%.2f Н"%limit) if m.torn else ("+%.2f Н"%(limit-m.load_n))
	margin_label.modulate=Color("ff836d" if m.torn else GREEN)
	for i in 2:
		var amount=[m.load_n,limit][i]
		bars[i].size.x=176*amount/(limit*1.12)
		amounts[i].text="%.2f Н"%amount
	mass.text="%.2f г"%(Model.SAMPLES[m.sample][4]*m.count)
	var light=Model.lightest(m.load_n,m.wet)
	best.text="Не выдержит даже 6 листов" if light.is_empty() else "Мин. масса   %s × %d   ·   %.2f г"%[Model.SAMPLES[light.material][0].left(1),light.count,light.mass]
	sliders[1].editable=not m.torn
	sliders[2].editable=not m.torn
	sliders[1].set_value_no_signal(m.set_wet*100)
	sliders[2].set_value_no_signal(m.load_n)
	values[0].text=str(m.count)
	values[1].text="%d%%"%roundi(m.set_wet*100)
	values[2].text="%.2f Н"%m.load_n
	graph.queue_redraw()
	force.queue_redraw()

func caption(x,y,s,color=GREY):
	graph.draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color(color))

func draw_chart():
	var peak=ceilf(Model.strength(1,m.count,0)/4.0)*4
	for j in 5:
		var x=32+82.5*j
		var y=166-34*j
		graph.draw_line(Vector2(x,30),Vector2(x,166),Color("43505b"))
		graph.draw_line(Vector2(32,y),Vector2(362,y),Color("43505b"))
		caption(0,y+5,str(int(peak*j/4)))
		caption(x-12,185,str(j*25)+"%")
	caption(0,15,"Сила, Н")
	caption(140,207,"Намокание")
	for i in 3:
		caption(205+58*i,15,"● "+Model.SAMPLES[i][0].left(1),CURVES[i])
		var start=Vector2(32,166-136*Model.strength(i,m.count,0)/peak)
		var end=Vector2(362,166-136*Model.strength(i,m.count,1)/peak)
		graph.draw_line(start,end,Color(CURVES[i]),3.5 if i==m.sample else 1.6,true)
	var pt=Vector2(32+330*m.wet,166-136*m.limit()/peak)
	graph.draw_dashed_line(pt,Vector2(pt.x,166),Color.WHITE,1.3,4)
	graph.draw_circle(pt,5,Color.WHITE)

func draw_probe():
	var pt=bench.camera.unproject_position(bench.punch.position+Vector3.UP*0.37)
	var base=pt-Vector2(0,92)
	var c=Color("ff7058" if m.torn else GREEN)
	force.draw_rect(Rect2(base-Vector2(47,42),Vector2(94,35)),Color("18222cee"))
	force.draw_string(ThemeDB.fallback_font,base+Vector2(-37,-17),"%.2f Н"%m.load_n,HORIZONTAL_ALIGNMENT_CENTER,74,18,Color.WHITE)
	if m.load_n>0:
		force.draw_line(base,pt-Vector2(0,15),c,6)
		force.draw_colored_polygon(PackedVector2Array([pt,pt+Vector2(-14,-22),pt+Vector2(14,-22)]),c)

func camera_input(event):
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		bench.yaw-=event.relative.x*0.008
		bench.pitch=clampf(bench.pitch+event.relative.y*0.006,0.03,1.35)
	elif event is InputEventKey and event.pressed and event.keycode==KEY_R:
		bench.yaw=0.07
		bench.pitch=0.40
	else: return
	bench.set_camera()
	force.queue_redraw()
