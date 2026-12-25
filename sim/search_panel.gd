extends ColorRect
const Params=preload("res://parameters.gd")

const Optimizer=preload("res://optimizer.gd")
const GREEN="63edc7"
const GREY="a7bdcb"
var lab
var opt
var retired=[]
var title
var status
var rows=[]
var lock_angle
var saved=[]
var source
var settings=[]
var chosen=-1
var running=false
var restore

func setup(parent_lab):
	lab=parent_lab
	size=Vector2(1440,900)
	color=Color("081018de")
	var page=lab.panel(self,Vector2(65,99),Vector2(1310,702),"19242e")
	lab.label(page,Vector2(34,22),"Подбор позы",32)
	title=lab.label(page,Vector2(35,76),"",18,GREY)
	lock_angle=CheckButton.new()
	lock_angle.text="Сохранить разворот"
	lock_angle.position=Vector2(740,31)
	lock_angle.add_theme_font_size_override("font_size",17)
	page.add_child(lock_angle)
	lock_angle.toggled.connect(func(_value): start())
	lab.button(page,Vector2(1045,28),222,"Закрыть    Esc",close)
	lab.panel(page,Vector2(34,117),Vector2(1240,1),"45525e")
	var headers=["Условия","Надёжно до → после","Балл до → после","Колено","Таз","Локоть","Руки"]
	var xs=[35,240,475,683,793,893,993]
	for i in headers.size():
		lab.label(page,Vector2(xs[i],137),headers[i],16,GREY)
	for i in 4:
		var y=170+i*85
		var line=lab.panel(page,Vector2(22,y),Vector2(1266,81),"202f3b")
		var cells=[]
		for j in xs.size():
			cells.append(lab.label(line,Vector2(xs[j]-22,8),"",19))
		var note=lab.label(line,Vector2(13,44),"",16,GREY)
		var apply=lab.button(line,Vector2(1082,18),164,"Применить",choose.bind(i))
		rows.append({"line":line,"cells":cells,"note":note,"apply":apply})
	status=lab.label(page,Vector2(34,529),"",18,GREEN)
	lab.label(page,Vector2(34,577),"Сначала сравниваем надёжный уклон. В пределах %s° от лидера решает балл на выбранном склоне."%str(Params.SLOPE_TIE_DEG).replace(".",","),16,GREY)
	lab.label(page,Vector2(34,608),"Отбор — %d проб, итог — %d. «Нет» — нет диапазона от 0°. Прочерк — поза недоступна. Моменты в Н·м, сила в Н."%[Params.SELECTION_COUNT,Params.FINAL_COUNT],16,GREY)
	lab.label(page,Vector2(34,646),"Для текущей позы сравнение с ручными настройками, для остальных — со стандартными.",16,GREY)
	restore=lab.button(page,Vector2(1016,641),248,"Вернуть исходную позу",undo)
	hide()

func open():
	visible=true
	if settings!=lab.parameters():
		source=lab.mode
		saved=lab.parameters()
		settings=saved.duplicate()
		chosen=-1
		start()
	else:
		display()

func start():
	if running:
		opt.cancel()
		retired.append(opt)
	running=true
	opt=Optimizer.new(saved[1],saved[6],saved[7],saved[8],lock_angle.button_pressed,source,saved.slice(2,6),saved[9],lab.hook_force(),saved[11],saved[12])
	title.text="Уклон %d°    ·    %s    ·    предел %d Н    ·    %s    ·    старт %d°    ·    зацеп %d%%    ·    голеностоп %d°"%[saved[1],Params.weather_label(saved[6]),opt.cap,"руки включены" if saved[8] else "руки отключены",saved[2],saved[10],saved[11]]
	display()

func _exit_tree():
	if opt!=null:
		opt.cancel()
		opt.finish_worker()
	for previous in retired: previous.finish_worker()

func _process(_delta):
	for i in range(retired.size()-1,-1,-1):
		if not retired[i].worker.is_alive():
			retired[i].finish_worker()
			retired.remove_at(i)
	if not visible or not running: return
	var old=opt.mode
	running=not opt.tick()
	if old!=opt.mode: display()
	if running:
		var progress=opt.progress()
		status.text="%s   ·   %s   ·   проверено %d поз"%[lab.MODES[opt.mode],progress[0],progress[1]]

func score_text(entry):
	return "—" if entry.score==null else ("%.1f"%entry.score).replace(".",",")

func angle_text(entry):
	if entry.score==null: return "—"
	return "нет" if entry.reliable==null else ("%.1f°"%entry.reliable).replace(".",",")

func display():
	restore.disabled=chosen<0
	var completed=[]
	for i in 4:
		var row=rows[i]
		var cells=row.cells
		var pending=i>=opt.mode
		var r=opt.best[i]
		row.line.color=Color("224944" if i==chosen else "202f3b")
		for c in cells: c.text="—"
		cells[0].text=lab.MODES[i]
		row.apply.disabled=pending or r.error or r.score==null
		if pending:
			row.note.text="В очереди"
			continue
		if r.error:
			row.note.text="Ошибка расчёта. Сравнение недоступно"
			continue
		if r.score==null:
			row.note.text="В проверенной сетке подходящей позы нет"
			continue
		completed.append(r)
		cells[1].text=angle_text(opt.baseline[i])+"  →  "+angle_text(r)
		cells[1].modulate=Color(GREEN)
		cells[2].text=score_text(opt.baseline[i])+"  →  "+score_text(r)
		for j in 4:
			cells[j+3].text=("%.1f"%[r.knee,r.hip,r.elbow,r.hands][j]).replace(".",",")
		row.note.text="Разворот %d°     ·     высота %d см     ·     наклон %d°     ·     смещение таза %+d см"%r.v
	if not running:
		var lead=Optimizer.winner(completed)
		var outcome="Сравнение неполное" if opt.numeric_errors else "Нет допустимых поз"
		if lead!=null:
			outcome="Нет надёжного диапазона от 0°" if lead.reliable==null else "Лучший результат   ·   "+lab.MODES[opt.best.find(lead)]
		status.text=outcome+"     /     проверено %d поз"%opt.checked
		if opt.numeric_errors: status.text+="     /     численных ошибок %d"%opt.numeric_errors

func choose(i):
	if i>=opt.mode or opt.best[i].error or opt.best[i].score==null: return
	chosen=i
	lab.apply_pose(i,opt.best[i].v,saved[8])
	settings=lab.parameters()
	close()

func undo():
	lab.apply_pose(source,saved.slice(2,6),saved[8])
	settings=saved.duplicate()
	chosen=-1
	close()

func close():
	hide()
	lab.get_viewport().gui_release_focus()
