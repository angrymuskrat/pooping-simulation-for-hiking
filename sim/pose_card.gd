extends Control

const Assessment=preload("res://assessment.gd")
const Score=preload("res://score.gd")
const Params=preload("res://parameters.gd")
const REASONS={"geometry":"геометрия позы","ankle":"голеностоп","limit":"лимит рук",
	"edge":"край опоры","slip":"скольжение","both":"скольжение и край","error":"ошибка расчёта"}
const MINT="63edc7"
const DIM="c3d1db"
const AMBER="ffbf54"
var key=[]
var pose
var model
var slope
var nominal={}
var reliable={}
var score=null
var parts={}
var cause=""
var peak=""
var pending=false
var job
var obsolete=false
var profile=0

func _ready():
	size=Vector2(314,184)
	position.x=21
	mouse_filter=Control.MOUSE_FILTER_PASS

func update_pose(p,settings,trial,angle,weather,scenario):
	pose=p
	model=settings
	slope=angle
	profile=scenario
	cause=REASONS.get(trial.cause,"")
	score=null
	parts={}
	peak=""
	if trial.holds:
		var r=Score.sample(p,trial,weather)
		parts=Score.breakdown(r,profile,model.limit)
		score=parts.total
		var loads=Score.loads(r,profile,model.limit)
		peak=["руки","колено","таз","локоть"][loads.find(loads.max())]
	var next=[p.support_mode,p.body,p.settings,model.mu,model.palm_mu,model.enabled,model.limit,model.hook,model.ankle]
	if next!=key:
		key=next
		if job!=null:
			if not obsolete: job.cancel()
			obsolete=true
		nominal={}
		reliable={}
		tooltip_text=""
		pending=true
	queue_redraw()

func _process(_delta):
	if job!=null:
		if not obsolete and job.ready.try_wait():
			nominal=job.nominal
			queue_redraw()
		if job.thread.is_alive(): return
		if not obsolete: nominal=job.nominal
		var result=job.thread.wait_to_finish()
		job=null
		if not obsolete: publish(result)
	if pending and is_visible_in_tree():
		job=Assessment.new()
		obsolete=false
		if job.start(pose,model)!=OK:
			job=null
			nominal={"cause":"error","last_ok":null,"boundary":null}
			publish(nominal)

func _exit_tree():
	if job!=null:
		job.cancel()
		job.thread.wait_to_finish()
		job=null

func publish(result):
	reliable=result
	pending=false
	if result.cause!="error":
		var stats=result.last_success if result.last_ok!=null else result.first_failure
		var angle=result.last_ok if result.last_ok!=null else result.failed_at
		tooltip_text=("На %.1f° держатся %d/%d (%.2f%%)\n95%%-й интервал Уилсона для доли успехов\n%.2f–%.2f%% · порог %d%%"%[angle,stats.successes,stats.total,100*stats.rate,100*stats.low,100*stats.high,Params.RELIABILITY_PERCENT]).replace(".",",")
	queue_redraw()

func _make_custom_tooltip(value):
	var panel=PanelContainer.new()
	var background=StyleBoxFlat.new()
	background.bg_color=Color("101c26")
	background.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel",background)
	var label=Label.new()
	label.text=value
	label.add_theme_font_size_override("font_size",16)
	panel.add_child(label)
	return panel

func reserve_text():
	if score==null or pending or reliable.last_ok==null: return "—"
	return ("%+.1f°"%(reliable.last_ok-slope)).replace(".",",").replace("-","−")

func text_at(x,y,value,px=16,color=DIM):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(color))

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("172029f2"))
	text_at(14,24,"Оценка позы",18,"f1f6fa")
	if score!=null:
		text_at(159,24,"Запас  "+reserve_text(),17,AMBER if not pending and reliable.last_ok!=null and reliable.last_ok<slope else MINT)
	var boundary="…"
	if not nominal.is_empty():
		boundary="нет" if nominal.boundary==null else ("%.1f°"%nominal.boundary).replace(".",",")
		if nominal.cause=="error": boundary="ошибка"
	text_at(14,50,"Предел",15)
	text_at(146,50,"Надёжно до",15)
	text_at(14,74,boundary,19,MINT)
	var value="уточняется…"
	if not pending:
		value="нет" if reliable.last_ok==null else ("%.1f°"%reliable.last_ok).replace(".",",")
		if reliable.cause=="error": value="ошибка"
	text_at(146,74,value,17,AMBER if pending else MINT)
	if not nominal.is_empty():
		var first=REASONS.get(nominal.cause,"")
		text_at(14,97,"Первый отказ — "+first if first!="" else "Без отказа до %d°"%Params.MAX_SLOPE_DEG,15)
	draw_line(Vector2(14,107),Vector2(size.x-14,107),Color("415261"))
	if score==null:
		text_at(14,134,"Поза не держится" if cause!="ошибка расчёта" else "Оценка недоступна",18,AMBER)
		text_at(14,159,"Причина — "+cause,16)
		return
	text_at(14,130,"Второй балл",16,"f1f6fa")
	text_at(193,130,("%.1f / 100"%score).replace(".",","),17,MINT)
	text_at(14,152,("Нагрузка %.1f/%d   ·   Обувь %.1f/%d"%[parts.load,Params.RESERVE_POINTS,parts.shoes,Params.SHOE_POINTS]).replace(".",","),15)
	text_at(14,173,"Пик нагрузки — "+peak+(" · без струи" if profile==3 else ""),15)
