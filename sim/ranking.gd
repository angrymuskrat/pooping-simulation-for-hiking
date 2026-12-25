extends Control
const Params=preload("res://parameters.gd")

const Series=preload("res://competition.gd")
const GREEN="63edc7"
const GREY="a9bdcb"
const AMBER="ffbd63"
const RED="f88276"
const WHITE="edf4f7"
const PAGE=5
const TABS=["Локации","Позы","Все 40 вариантов","Сравнить М / Ж"]
var lab
var run
var saved=[]
var replay_weather
var page=0
var tab=0
var selected=0
var retired=[]
var ground=1
var idx=8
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
var paused=false
var profile_button
var profile=0

func cycle_profile():
	profile=(profile+1)%4
	if tab==3: tab=0
	run.profile=profile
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
	cap.min_value=Params.HAND_MIN_N
	cap.max_value=Params.HAND_MAX_N
	cap.step=Params.HAND_STEP_N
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
	if run==null or lab.ankle.value!=saved[11] or (lab.cap.value!=saved[7] and (replay_weather==null or lab.cap.value!=run.cap)):
		cap.set_value_no_signal(lab.cap.value)
		begin()
	else:
		if replay_weather==null: saved=lab.parameters()
		sync()

func close():
	hide()
	lab.get_viewport().gui_release_focus()

func begin():
	if run!=null and not run.done:
		run.cancel()
		retired.append(run)
	saved=lab.parameters()
	replay_weather=null
	run=Series.new(cap.value,lab.ankle_limit())
	run.profile=profile
	paused=false
	message=""
	page=0
	selected=0
	ground=1
	idx=8
	sync()

func toggle():
	if run.done: begin()
	else:
		paused=not paused
		sync()

func _exit_tree():
	if run!=null:
		run.cancel()
		run.join()
	for previous in retired: previous.join()

func _process(_delta):
	for i in range(retired.size()-1,-1,-1):
		var previous=retired[i]
		if previous.jobs.keys().all(func(job): return WorkerThreadPool.is_task_completed(job)):
			previous.join()
			retired.remove_at(i)
	if visible and run!=null and not run.done and not paused:
		if run.tick(): sync()
		queue_redraw()

func switch_tab(i):
	tab=i
	page=0
	selected=0
	sync()

func turn(d):
	page=clampi(page+d,0,(site_rows.size()-1)/PAGE)
	selected=page*PAGE
	sync()

func group():
	var book=run.rankings[profile]
	return [book.sites,book.poses,book.rows][tab]

func sync():
	if run==null: return
	var ready=run.done and run.errors==0
	profile_button.disabled=not ready
	profile_button.text="Два профиля" if tab==3 else "Профиль   ·   "+Series.PROFILES[profile]
	site_rows=group() if ready and tab!=3 else []
	for i in TABS.size():
		tab_buttons[i].modulate=Color(GREEN if tab==i else WHITE)
		tab_buttons[i].disabled=not ready
	start_button.text="Новая серия" if run.done else ("Продолжить" if paused else "Пауза")
	cap.editable=run.done
	prev.visible=ready and site_rows.size()>PAGE
	next.visible=prev.visible
	prev.disabled=page==0
	next.disabled=(page+1)*PAGE>=site_rows.size()
	export_button.disabled=not ready
	replay_button.visible=ready and tab!=3
	reset.visible=ready and tab!=3
	if ready and tab!=3:
		replay_button.disabled=site_rows[selected].cases[ground].nominal.boundary==null
	queue_redraw()

func apply(params):
	lab.locked=true
	lab.sliders[0].value=params[1]
	lab.weather=params[6]
	lab.hook.value=params[10]
	lab.ankle.value=params[11]
	lab.cap.value=params[7]
	lab.no_stream=params.size()>12 and params[12]
	lab.body=params[9] if params.size()>9 else 0
	lab.apply_pose(params[0],params.slice(2,6),params[8])
	lab.reset_view()
	close()

func restore():
	replay_weather=null
	apply(saved)

func replay():
	var r=site_rows[selected].cases[ground]
	var v=r.v
	replay_weather=run.grounds[ground]
	apply([r.mode,idx,v[0],v[1],v[2],v[3],replay_weather,run.cap,r.mode!=0,r.body,100.0*r.hook/Params.HOOK_MAX_N,run.ankle_limit,profile==3])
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

func _gui_input(e):
	if not run or not run.done or run.errors: return
	if not e is InputEventMouseButton or not e.pressed or e.button_index!=MOUSE_BUTTON_LEFT: return
	var x=e.position.x
	var y=e.position.y
	if tab==3:
		var i=floori((y-234)/63)
		if i>=0 and i<Series.TECHNIQUES:
			profile=1 if x<720 else 2
			run.profile=profile
			tab=1
			page=i/PAGE
			selected=i
			sync()
		return
	if y>=202 and y<202+PAGE*58:
		var i=page*PAGE+floori((y-202)/58)
		if i<site_rows.size():
			selected=i
			if x>=640 and x<1330: ground=int((x-640)/230)
	elif y>=534 and y<590 and x>=55 and x<895:
		ground=int((x-55)/280)
	elif y>=747 and y<800 and x>=62 and x<1028:
		idx=int((x-62)/21)
	sync()

static func number(value):
	return "—" if value==null else ("%.1f"%value).replace(".",",")

static func degrees(value):
	return "нет" if value==null else number(value)+"°"

static func place(row):
	return "—" if row.place==null else str(row.place)

func comparison_board():
	for col in 2:
		var x=44+col*684
		var book=run.rankings[col+1]
		txt(x,191,["Мужской","Женский"][col]+"   ·   %d Н"%run.limit(col+1),23,GREEN)
		for label in [[0,"Место"],[94,"Техника"],[428,"Азимут"],[535,"Худший уклон"]]:
			txt(x+label[0],219,label[1],15,GREY)
		for i in book.poses.size():
			var row=book.poses[i]
			var y=234+i*63
			rect(x,y,662,59,"202e3a")
			txt(x+14,y+36,place(row),21,GREEN)
			txt(x+94,y+36,Series.title(row.cases[0]),18)
			txt(x+428,y+36,"%d°"%row.yaw,18)
			txt(x+554,y+36,degrees(row.reliable),19)
	txt(44,800,"Нажмите строку, чтобы выбрать погоду и открыть позу в редакторе.",18,GREY)

func _draw():
	if run==null: return
	rect(0,0,1440,900,"131c25")
	txt(36,60,"Рейтинг по уклону",26)
	txt(643,57,"База рук, Н",18,GREY)
	if not run.done:
		txt(202,332,"Пауза" if paused else "Подбор поз для трёх погод",32)
		rect(202,373,1036,14,"334353")
		rect(202,373,1036*float(run.checks)/run.total,14,GREEN)
		txt(202,435,"%d из %d сочетаний    ·    3 тела    ·    8 техник    ·    5 разворотов"%[run.checks,run.total],21)
		txt(202,484,"Отбор на %d пробах. Независимая проверка на %d. Расчёт занимает несколько минут."%[Params.SELECTION_COUNT,Params.FINAL_COUNT],18,GREY)
		return
	if run.errors:
		txt(55,320,"Серия не засчитана. Ошибок расчёта: %d"%run.errors,24,RED)
		return
	txt(777,126,"%d Н   ·   голеностоп %d°   ·   модель %s"%[run.limit(profile),run.ankle_limit,Series.VERSION],16,GREY)
	if tab==3:
		comparison_board()
	else:
		draw_rows()
	if message!="": txt(48,877,message,16,AMBER)

func draw_rows():
	if next.visible: txt(1161,126,"%d / %d"%[page+1,ceili(float(site_rows.size())/PAGE)])
	for pair in [[50,"Место"],[130,"Локация и техника"],[414,"Азимут"],[515,"Худший"]]:
		txt(pair[0],185,pair[1],16,GREY)
	for g in 3:
		txt(654+230*g,185,run.grounds[g].name+"   ·   место / уклон",16,GREEN if g==ground else GREY)
	for n in range(page*PAGE,mini(site_rows.size(),(page+1)*PAGE)):
		var row=site_rows[n]
		var y=202+(n-page*PAGE)*58
		rect(36,y,1366,55,"234641" if n==selected else "202e3a")
		if n==selected: rect(36,y,4,55,GREEN)
		txt(64,y+35,place(row),22,GREEN)
		txt(130,y+34,Series.title(row.cases[0]),17)
		txt(421,y+34,"%d°"%row.yaw,18)
		txt(516,y+34,degrees(row.reliable),18,AMBER)
		for g in 3:
			var item=row.weather[g]
			txt(666+230*g,y+34,place(item)+"     /     "+degrees(item.reliable),18,GREEN if g==ground else WHITE)
	var row=site_rows[selected]
	var c=row.cases[ground]
	var item=row.weather[ground]
	txt(50,518,"Общее место определяет худшая погода. В пределах %s° от лидера группы сравниваем баллы на общих уклонах."%str(Params.SLOPE_TIE_DEG).replace(".",","),16,GREY)
	for g in 3:
		rect(55+280*g,534,272,52,"285249" if g==ground else "20303b")
		txt(74+280*g,567,Params.weather_label(run.grounds[g]),18,GREEN if g==ground else WHITE)
	txt(932,567,"Зацеп %d Н    ·    трение ладоней %s"%[c.hook,str(run.grounds[ground].palm).replace(".",",")],17,GREY)
	txt(56,626,"%s     ·     разворот %d°     ·     высота %d см     ·     наклон %d°     ·     сдвиг %+d см"%[Series.title(c),c.v[0],c.v[1],c.v[2],c.v[3]],20)
	txt(56,666,"Надёжно до %s     ·     предел %s     ·     первый отказ — %s"%[degrees(c.reliable),degrees(c.nominal.boundary),Series.REASONS[c.nominal.cause]],20,GREEN)
	txt(56,704,"Балл в группе ничьей     ·     общий %s     ·     по погоде %s     ·     прочерк — нет сравнения"%[number(row.score),number(item.score)],16,GREY)
	txt(56,738,"Уклон для редактора   %d°"%idx,17)
	for angle in Params.MAX_SLOPE_DEG+1:
		var x=62+angle*21
		var ok=c.reliable!=null and angle<=c.reliable
		rect(x,754,18,23,AMBER if angle==idx else ("39776e" if ok else "354450"))
		if angle%5==0: txt(x,798,angle,14,GREY)
	txt(56,833,"Выберите строку, погоду и уклон. Зелёная полоса показывает надёжный диапазон от 0°.",16,GREY)
