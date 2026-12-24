extends Control

const Series=preload("res://series.gd")
const GREEN="63edc7"
const GREY="a9bdcb"
const AMBER="ffbd63"
const RED="f88276"
const WHITE="edf4f7"
const TABS=["Локации","Позы","Все 20 вариантов","Сравнить М / Ж"]
var lab
var run
var saved=[]
var page=0
var tab=0
var selected=0
var stage=2
var ground=1
var idx=4
var cap
var start_button
var export_button
var replay_button
var prev
var next
var reset
var tab_buttons=[]
var site_rows=[]
var message=""
var hover=null
var paused=false
var profile_button
var profile=0

func cycle_profile():
	profile=(profile+1)%4
	if tab==3: tab=0
	run.profile=profile
	run.finish()
	page=0
	selected=0
	message=""
	sync()

func setup(host):
	lab=host
	size=Vector2(1440,900)
	mouse_filter=Control.MOUSE_FILTER_STOP
	profile_button=lab.button(self,Vector2(374,30),251,"",cycle_profile)
	profile_button.modulate=Color("69dfff")
	for i in TABS.size():
		tab_buttons.append(lab.button(self,Vector2([36,197,329,557][i],99),[150,121,217,198][i],TABS[i],switch_tab.bind(i)))
	cap=SpinBox.new()
	cap.min_value=10
	cap.max_value=750
	cap.step=10
	cap.position=Vector2(805,30)
	cap.size=Vector2(103,42)
	add_child(cap)
	cap.value_changed.connect(func(_value): sync())
	start_button=lab.button(self,Vector2(923,30),181,"Новая серия",toggle)
	export_button=lab.button(self,Vector2(1115,30),112,"CSV",export_csv)
	lab.button(self,Vector2(1239,30),162,"Закрыть   Esc",close)
	prev=lab.button(self,Vector2(1240,99),73,"Назад",turn.bind(-1))
	next=lab.button(self,Vector2(1326,99),75,"Далее",turn.bind(1))
	replay_button=lab.button(self,Vector2(1096,737),287,"Открыть на склоне",replay)
	replay_button.modulate=Color(GREEN)
	reset=lab.button(self,Vector2(1096,790),287,"Вернуть исходную позу",restore)
	hide()

func open():
	visible=true
	if run==null:
		saved=lab.parameters()
		cap.set_value_no_signal(lab.cap.value)
		begin()
	else:
		sync()

func close():
	hide()
	lab.get_viewport().gui_release_focus()

func begin():
	saved=lab.parameters()
	run=Series.new(cap.value)
	run.profile=profile
	paused=false
	message=""
	hover=null
	page=0
	selected=0
	stage=2
	ground=1
	idx=4
	sync()

func toggle():
	if run.done: begin()
	else:
		paused=not paused
		sync()

func _process(_delta):
	if visible and run!=null and not run.done and not paused:
		if run.tick(8500): sync()
		queue_redraw()

func switch_tab(i):
	tab=i
	page=0
	selected=0
	sync()

func turn(d):
	page=clampi(page+d,0,3)
	selected=page*5
	sync()

func group():
	return [run.sites,run.poses,run.rows][tab]

func sync():
	if run==null: return
	var ready=run.done and run.errors==0
	profile_button.disabled=not ready
	profile_button.text="Два профиля" if tab==3 else "Профиль   ·   "+Series.Flight.MODES[profile]
	site_rows=group() if ready and tab!=3 else []
	for i in TABS.size():
		tab_buttons[i].modulate=Color(GREEN if tab==i else WHITE)
		tab_buttons[i].disabled=not ready
	start_button.text="Новая серия" if run.done else ("Продолжить" if paused else "Пауза")
	cap.editable=run.done
	prev.visible=ready and tab==2
	next.visible=prev.visible
	prev.disabled=page==0
	next.disabled=page==3
	export_button.disabled=not ready
	replay_button.visible=ready and tab!=3
	reset.visible=ready and tab!=3
	if ready and tab!=3:
		var r=site_rows[selected].stages[stage].trials[ground*16+idx]
		replay_button.disabled=r.state=="invalid"
	queue_redraw()

func apply(params):
	lab.locked=true
	lab.sliders[0].value=params[1]
	lab.wet=params[6]
	lab.cap.value=params[7]
	lab.body=params[9] if params.size()>9 else 0
	lab.apply_pose(params[0],params.slice(2,6),params[8])
	lab.reset_view()
	close()

func restore():
	apply(saved)

func replay():
	var r=site_rows[selected]
	var v=r.stages[stage].v
	apply([r.mode,Series.TEST[idx],v[0],v[1],v[2],v[3],ground==1,run.cap,stage==2 and r.mode!=0,profile if profile<3 else 0])
	lab.flight.choose(maxi(0,profile-1))

func export_csv():
	var path=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join("Birch-"+Time.get_datetime_string_from_system().replace(":","-")+"-"+str(Time.get_ticks_msec()))
	if run.save_summary(path+"-ranking.csv") and run.save_csv(path+"-trials.csv") and run.save_summary(path+"-men.csv",1) and run.save_summary(path+"-women.csv",2):
		message="В «Загрузках» сохранены оба рейтинга, активная таблица и протокол   ·   "+path.get_file()
	else: message="Не удалось записать CSV в «Загрузки»"
	queue_redraw()

func rect(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),Color(c))

func txt(x,y,s,px=17,c=WHITE):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),str(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(c))

func cell(pos):
	var x=int(floor((pos.x-302)/46.0))
	var y=int(floor((pos.y-602)/34.0))
	if x<0 or x>=16 or y<0 or y>=6: return null
	return Vector2i(x,y)

func _gui_input(e):
	if tab==3 and run and run.done and not run.errors and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		var column=1 if e.position.x<720 else 2
		for section in 2:
			var top=[242,509][section]
			var index=floori((e.position.y-top)/51)
			if index>=0 and index<3+section:
				profile=column
				run.profile=profile
				run.finish()
				switch_tab(section)
				selected=index
				stage=2
				sync()
				return
	if site_rows.is_empty(): return
	if e is InputEventMouseMotion:
		var h=cell(e.position)
		if hover!=h:
			hover=h
			queue_redraw()
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if h!=null or (e.position.y>=202 and e.position.y<202+min(5,site_rows.size())*54) else Control.CURSOR_ARROW
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		var hit=cell(e.position)
		if hit!=null:
			idx=hit.x
			ground=hit.y%2
			stage=hit.y/2
			sync()
		elif e.position.y>=202 and e.position.y<472:
			var n=page*5+int((e.position.y-202)/54)
			if n<site_rows.size():
				selected=n
				sync()

func _get_tooltip(pos):
	if site_rows.is_empty(): return ""
	var hit=cell(pos)
	if hit==null: return ""
	var trial=site_rows[selected].stages[hit.y/2].trials[(hit.y%2)*16+hit.x]
	return "%d°  ·  %s"%( [hit.x*2,trial.reason] )+("  ·  %.1f Н"%trial.hands if trial.has("hands") else "")

func comparison_board():
	for col in 2:
		var x=36+col*695
		var tint=GREEN if col==0 else AMBER
		var book=run.rankings[col+1]
		txt(x+10,187,["Мужской профиль","Женский профиль"][col],26,tint)
		for section in 2:
			var list=book.sites if section==0 else book.poses
			var top=[242,509][section]
			for pair in [[9,"Локации" if section==0 else "Позы"],[227,"Азимут"],[303,"Таз"],[367,"Корпус"],[448,"Успехи"],[534,"Струя"],[605,"Баллы"]]:
				txt(x+pair[0],top-16,pair[1],15,GREY)
			for i in list.size():
				var r=list[i]
				var y=top+51*i
				rect(x,y,671,47,"24403e" if i==0 else "20303d")
				txt(x+10,y+31,Series.place(list,i),19,tint)
				txt(x+41,y+30,Series.SITES[r.mode] if section==0 else Series.TECHNIQUES[r.mode],18)
				txt(x+232,y+30,"%d°"%r.v[0],17)
				txt(x+301,y+30,"%d см"%r.v[1],16)
				txt(x+380,y+30,"%d°"%r.v[2],17)
				txt(x+453,y+30,"%d/32"%r.successes,17)
				txt(x+528,y+30,"%.1f%%"%r.jet if r.common else "—",16)
				txt(x+608,y+30,"%.1f"%(r.quality/10.0) if r.common else "—",18,tint)
	txt(45,762,"Нажмите на строку, чтобы открыть подробный рейтинг выбранного профиля и проверить позу на склоне.",19)
	txt(45,802,"Сначала сравниваем худший грунт и сумму успехов. Баллы решают при равенстве. Струя — доля проб с попаданием на обувь.",17,GREY)
	txt(45,834,"ANSUR II   ·   М 175,6 см / 85,5 кг   ·   Ж 162,8 см / 67,8 кг   ·   Условные лимиты рук %.0f / %.0f Н"%[run.limit(1),run.limit(2)],17,GREY)
	txt(45,875,message,16,GREEN)

func _draw():
	if run==null: return
	rect(0,0,1440,900,"131c25")
	txt(36,60,"Рейтинг локаций и поз",26)
	txt(643,57,"База рук, Н",18,GREY)
	if not run.done:
		txt(202,332,"Пауза" if paused else ["База","М","Ж"][run.body]+"   /   "+Series.TECHNIQUES[run.current/5],32)
		rect(202,373,1036,14,"334353")
		rect(202,373,1036*float(run.checks)/run.total,14,GREEN)
		txt(202,435,"%d из %d расчётов    ·    Разворот %d°    ·    Сухой и мокрый грунт"%[run.checks,run.total,run.current%5*45],21)
		txt(202,484,"Подбор на 5 уклонах. Независимая проверка на 16 других уклонах без изменения позы.",18,GREY)
		return
	if run.errors:
		txt(55,320,"Серия не засчитана. Ошибок расчёта: %d"%run.errors,24,RED)
		return
	txt(777,126,"%d Н   ·   %d расчётов   ·   0–30°"%[run.limit(profile),run.checks+run.extra_checks],17,GREY)
	if tab==3:
		comparison_board()
		return
	if tab==2: txt(1161,126,"%d / 4"%(page+1))
	for pair in [[50,"Место"],[122,"Локация и поза"],[421,"Азимут"],[504,"Сухо"],[580,"Мокро"],[658,"Руки, Н"],[743,"Δ, °"],[820,"Вид"],[902,"Скрыто"],[993,"Груз"],[1077,"Скат"],[1165,"Струя"],[1287,"Баллы"]]:
		txt(pair[0],185,pair[1],16,GREY)
	for n in range(page*5,mini(site_rows.size(),page*5+5)):
		var row=site_rows[n]
		var y=202+(n-page*5)*54
		rect(36,y,1366,51,"234641" if n==selected else "202e3a")
		if n==selected: rect(36,y,4,51,GREEN)
		txt(64,y+34,Series.place(site_rows,n),22,GREEN)
		txt(122,y+33,Series.SITES[row.mode]+"  /  "+Series.TECHNIQUES[row.mode],17)
		txt(432,y+33,"%d°"%row.v[0],18)
		for w in 2:
			var count=row.stages[2].counts[w]
			var x=502+w*76
			txt(x,y+27,"%d/16"%count,16)
			rect(x,y+36,54,4,"11202a")
			rect(x,y+36,54*count/16.0,4,GREEN if w==0 else "76bff0")
		txt(814,y+32,"%.1f%%"%row.view if row.common else "—",16,GREEN)
		txt(901,y+32,"%.1f%%"%row.privacy if row.common else "—",16,AMBER)
		for i in 3:
			var value=[row.risks[0],row.risks[1],row.jet][i]
			txt(990+86*i,y+32,"%.1f%%"%value if row.common and (i!=2 or profile!=3) else "—",16,RED if value>0 else GREY)
		txt(1290,y+33,"%.1f"%(row.quality/10.0) if row.common else "—",21)
		txt(660,y+32,"%.1f"%(row.effort/10.0) if row.common else "—",17)
		txt(740,y+32,"%.1f°"%(row.gap/10.0) if row.common else "—",17,AMBER)
	if tab==0:
		txt(49,407,"Для каждой локации показан лучший вариант. Оба упора на валун сравниваются во вкладке «Позы».",17,GREY)
	if tab!=2:
		txt(49,461,"Груз и струя — доля попаданий на обувь. Скат — путь от 25 см. Кнопка «Профиль» меняет сценарий рейтинга.",16,GREY)
	var row=site_rows[selected]
	var test=row.stages[stage]
	rect(36,488,1366,366,"1c2a36")
	txt(56,527,Series.TECHNIQUES[row.mode]+"   ·   %d°"%row.v[0],23,GREEN)
	txt(445,525,"Высота %d см    ·    наклон %d°    ·    смещение %+d см"%[test.v[1],test.v[2],test.v[3]],17)
	txt(56,565,"Этап",16,GREY)
	txt(302,565,"Уклон, °     /     выберите ячейку, чтобы открыть опыт на склоне",16,GREY)
	for i in 16: txt(313+i*46,593,i*2,15,GREY)
	for j in 6:
		var y=602+j*34
		var st=j/2
		var w=j%2
		txt(55,y+21,["База без рук","Без рук","С опорой" if row.mode else "Итог"][st],16)
		txt(197,y+21,"Мокро" if w else "Сухо",15,"76bff0" if w else GREY)
		for i in 16:
			var r=row.stages[st].trials[w*16+i]
			var col={"ok":"3eb99c","invalid":"596876","limit":"efae4f"}.get(r.state,"cf5e58")
			rect(302+i*46,y,42,27,col)
			if r.state!="ok": txt(318+i*46,y+19,{"invalid":"–","limit":"!"}.get(r.state,"×"),17)
			if (idx==i and j==stage*2+ground) or hover==Vector2i(i,j):
				draw_rect(Rect2(303+i*46,y+1,40,25),Color.WHITE,false,2.0)
	var trial=test.trials[ground*16+idx]
	if trial.has("cargo"):
		txt(985,525,"Из 9    груз %d    скат %d    струя М %d / Ж %d"%[trial.cargo,trial.roll,trial.male,trial.female],16,AMBER)
	txt(1096,563,"%d°   ·   %s"%[idx*2,"Мокро" if ground else "Сухо"],20)
	txt(1096,596,trial.reason,17,GREEN if trial.state=="ok" else RED)
	txt(1096,627,"Руки    %.1f Н"%trial.hands if trial.has("hands") else "Руки    —")
	txt(1096,657,"Колено    %.1f Н·м"%trial.knee if trial.has("knee") else "Колено    —")
	var before=Series.first_failure(row.stages[1],ground)
	var after=Series.first_failure(row.stages[2],ground)
	txt(1096,691,"Первый отказ без / с опорой" if row.mode else "Первый отказ без опоры",15,GREY)
	var comparison=("%d°"%before if before>=0 else ">30°")
	if row.mode:
		comparison+="   /   "+("%d°"%after if after>=0 else ">30°")
		if before>=0 and after>=0: comparison+="    (%+d°)"%(after-before)
	txt(1096,719,comparison,18)
	txt(55,835,"■ Успех",15,GREEN)
	txt(172,835,"× Нет равновесия",15,RED)
	txt(372,835,"! Лимит рук",15,AMBER)
	txt(521,835,"– Поза недоступна",15,GREY)
	txt(36,883,message if message!="" else "При равных успехах    •    руки 28    •    поза 20    •    вид и приватность по 16    •    груз 10    •    скат 5    •    струя 5    •    L на склоне — траектории",16,GREY)
