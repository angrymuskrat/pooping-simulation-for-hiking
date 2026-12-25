extends RefCounted
const Evaluation=preload("res://evaluation.gd")
const Params=preload("res://parameters.gd")

const Pose=preload("res://pose.gd")
const Score=preload("res://score.gd")
const Flight=preload("res://flight.gd")
var profile=0
var flight_cache={}
const Balance=preload("res://balance.gd")
const TRAIN=[1,9,15,21,29]
const TEST=[0,2,4,6,8,10,12,14,16,18,20,22,24,26,28,30]
const SITES=["Открытый склон","Берёза","Валун","Валун"]
const TECHNIQUES=["Без опоры","Хват за ствол","Упор спереди","Упор сзади"]
const STAGES=["Исходная без рук","Подбор без рук","Подбор с опорой"]
const REASONS={"ok":"Успех","edge":"Выход за край","slip":"Скольжение","both":"Скольжение и край","limit":"Лимит рук","error":"Ошибка расчёта"}
var cap:float
var done=false
var rows=[]
var sites=[]
var poses=[]
var candidates=[]
var current=0
var checks=0
var errors=0
var training_best=[]
var books=[[],[],[],[]]
var rankings=[]
var extra_checks=0
var body=0
func limit(i):
	return Params.hand_limit(cap,i if i<3 else 0)

var total=60*(28*TRAIN.size()*2+3*TEST.size()*2)

var grounds
var hook_n:float
var ankle_limit:float
var friction_rays=Balance.FRICTION_RAYS

func _init(limit,weather=Params.WET,hook=0.0,ankle=Params.ANKLE_DEFAULT_DEG):
	ankle_limit=ankle
	hook_n=hook
	grounds=[Params.DRY,Params.WET if weather==Params.DRY else weather]
	cap=limit
	prepare()

func prepare():
	var mode=current/5
	var yaw=current%5*45
	candidates=[[yaw,Pose.PRESETS[mode][0],Pose.PRESETS[mode][1],0]]
	for h in [40,50,60]:
		for lean in [10,28,46]:
			for shift in [-8,0,8]:
				candidates.append([yaw,h,lean,shift])
	training_best=[]

func measure(mode,v,slope,weather,hands):
	checks+=1
	var p=Pose.new(mode,slope,v[0],v[1],v[2],v[3],body)
	var r=Evaluation.new(weather.mu,hands,limit(body),weather.palm,hook_n,ankle_limit,friction_rays).evaluate(p)
	if r.state=="invalid": return r
	if r.state=="error": errors+=1
	if r.state not in ["ok","limit"]: return {"state":r.state,"reason":REASONS[r.state]}
	var state=r.state
	var result={"state":state,"reason":REASONS[state],"hands":r.effort,
		"left":p.trunk_thigh(0),"right":p.trunk_thigh(1),"gap":p.squat_gap(),
		"knee":r.knees.max(),"hip":r.hips.max(),"elbow":r.elbows.max()}
	enrich(result,p,mode,v,slope,weather)
	return result

func enrich(result,p,mode,v,slope,weather):
	# Flight depends on the hip, shoe frame and support, independent of trunk lean.
	var key=str([mode,v[0],v[1],v[3],slope,weather])
	if not flight_cache.has(key):
		flight_cache[key]=Flight.new(p,mode,weather).summary()
	result.merge(flight_cache[key])

func validate_pose(mode,v,base):
	var stages=[base,run_set(mode,v,TEST,false),run_set(mode,v,TEST,mode!=0)]
	var final=stages[2]
	return {"id":current,"mode":mode,"v":v,"stages":stages,"worst":final.worst,"successes":final.successes}

func run_set(mode,v,angles,hands):
	var trials=[]
	var counts=[0,0]
	for ground in grounds.size():
		var weather=grounds[ground]
		for slope in angles:
			var r=measure(mode,v,slope,weather,hands)
			trials.append(r)
			if r.state=="ok":
				counts[ground]+=1
	var successes=counts[0]+counts[1]
	return {"v":v,"trials":trials,"counts":counts,"worst":counts.min(),"successes":successes}

static func primary(row):
	return row.worst*1000000+row.successes*10000

static func common_indices(group):
	var indices=[]
	for i in group[0].trials.size():
		if group.all(func(stage): return stage.trials[i].state=="ok"):
			indices.append(i)
	return indices

func mean_score(stage,indices,scenario):
	if indices.is_empty(): return null
	var total_points=0.0
	for i in indices:
		total_points+=Score.points(stage.trials[i],scenario,limit(scenario))
	return total_points/indices.size()

func choose_training(group):
	var best=group[0]
	if group.size()==1: return best.v
	var indices=common_indices(group)
	if indices.is_empty(): return best.v
	var high=mean_score(best,indices,body)
	for i in range(1,group.size()):
		var points=mean_score(group[i],indices,body)
		if points>high:
			high=points
			best=group[i]
	return best.v

func tick(usec=6500):
	var end=Time.get_ticks_usec()+usec
	while not done and Time.get_ticks_usec()<end:
		var mode=current/5
		if not candidates.is_empty():
			var v=candidates.pop_front()
			var trial=run_set(mode,v,TRAIN,mode!=0)
			if not training_best.is_empty() and primary(trial)>primary(training_best[0]):
				training_best.clear()
			if training_best.is_empty() or primary(trial)==primary(training_best[0]):
				training_best.append(trial)
			continue
		var chosen=choose_training(training_best)
		var base=run_set(mode,[chosen[0],Pose.PRESETS[mode][0],Pose.PRESETS[mode][1],0],TEST,false)
		var row=validate_pose(mode,chosen,base)
		books[body].append(row)
		if body==0: books[3].append(row.duplicate())
		current+=1
		if current==20 and body<2:
			body+=1
			current=0
			flight_cache.clear()
		if current==20:
			done=true
			if errors==0:
				for j in 4: rankings.append(rank_book(books[j],j))
				finish()
		else: prepare()
	return done

func finish():
	var book=rankings[profile]
	rows=book.rows
	sites=book.sites
	poses=book.poses

func rank_book(rows,profile):
	var poses=[]
	var sites=[]
	# One common intersection per tie group prevents circular pairwise comparisons.
	for row in rows:
		var effort=0.0
		var gap=0.0
		var counts=[0,0,0,0]
		var group=rows.filter(func(other): return primary(other)==primary(row))
		var indices=common_indices(group.map(func(other): return other.stages[2]))
		var common=indices.size()
		row.score=mean_score(row.stages[2],indices,profile)
		for i in indices:
			var trial=row.stages[2].trials[i]
			effort+=trial.hands
			gap+=trial.gap
			counts[0]+=trial.cargo
			counts[1]+=trial.roll
			counts[2]+=trial.male
			counts[3]+=trial.female
		row.effort=roundi(10*effort/maxi(1,common)) if common else -1
		row.common=common
		row.gap=roundi(10*gap/maxi(1,common)) if common else -1
		row.risks=counts.map(func(c): return 100.0*c/maxi(1,common*Flight.N))
		row.jet=Score.jet(profile,row.risks[2],row.risks[3])
		row.key=primary(row)+(row.score if common else 0.0)
	rows.sort_custom(func(a,b): return a.key>b.key if a.key!=b.key else a.id<b.id)
	var used=[]
	for row in rows:
		if row.mode not in used:
			used.append(row.mode)
			poses.append(row)
		if SITES[row.mode] not in used:
			used.append(SITES[row.mode])
			sites.append(row)
	return {"rows":rows,"poses":poses,"sites":sites}

static func place(group,i):
	while i>0 and group[i].key==group[i-1].key: i-=1
	return i+1

static func first_failure(stage,ground):
	for i in TEST.size():
		if stage.trials[ground*TEST.size()+i].state!="ok": return TEST[i]
	return -1

func body_data(i):
	if i not in [1,2]: return ["",75,"",1,1]
	return [Pose.HEIGHT[i],Pose.KG[i],Pose.BREADTH[i],Params.ARM[i],Params.LEG[i]]

func save_csv(path):
	if not done or errors: return false
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f: return false
	f.store_string("\uFEFF")
	f.store_csv_line(["Место среди 20","Локация","Поза","Этап","Руки включены","Лимит Н","Грунт","Трение","Уклон","Разворот","Высота см","Наклон","Смещение см","Итог","Усилие Н","Колено Нм","Таз Нм","Локоть Нм","Корпус-бедро Л °","Корпус-бедро П °","Отклонение от %s°"%Params.SQUAT_REFERENCE_DEG,"Груз на обуви из 9","Скат от 25 см из 9","Струя М на обуви из 9","Струя Ж на обуви из 9","Режим","Рост мм","Масса кг","Ширина бёдер мм","Сила рук ×","Сила ног ×","Зацеп Н","Предел голеностопа °"],";")
	for n in rows.size():
		var row=rows[n]
		for s in 3:
			var st=row.stages[s]
			for i in st.trials.size():
				var weather=grounds[i/TEST.size()]
				var r=st.trials[i]
				var values=[place(rows,n),SITES[row.mode],TECHNIQUES[row.mode],STAGES[s] if row.mode or s!=2 else "Подбор без опоры",int(s==2 and row.mode!=0),limit(profile),weather.name,weather.mu,TEST[i%TEST.size()]]
				values.append_array(st.v)
				values.append(r.reason)
				for k in ["hands","knee","hip","elbow","left","right","gap","cargo","roll","male","female"]:
					values.append("%.3f"%r[k] if r.has(k) else "")
				values.append(Flight.MODES[profile])
				values.append_array(body_data(profile))
				values.append_array([hook_n,ankle_limit])
				f.store_csv_line(PackedStringArray(values.map(func(value): return str(value))),";")
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	return ok

func save_summary(path,which=-1):
	if not done or errors: return false
	var scenario=profile if which<0 else which
	var book=rankings[scenario]
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f: return false
	f.store_string("\uFEFF")
	f.store_csv_line(["Раздел","Место","Локация","Поза","Разворот","Высота см","Наклон","Смещение см","Лимит Н","Сухо из 16",grounds[1].name+" из 16","Худший грунт %","Общих испытаний","Среднее усилие Н","Исходная без рук из 32","Подбор без рук из 32","Итог из 32","Среднее отклонение от %s°"%Params.SQUAT_REFERENCE_DEG,"Груз на обуви %","Скат от 25 см %","Струя М на обуви %","Струя Ж на обуви %","Режим","Рост мм","Масса кг","Ширина бёдер мм","Сила рук ×","Сила ног ×","Зацеп Н","Предел голеностопа °"],";")
	var groups=[book.sites,book.poses,book.rows]
	for g in 3:
		var group=groups[g]
		for i in group.size():
			var r=group[i]
			var values=[["Локации","Позы","Все варианты"][g],place(group,i),SITES[r.mode],TECHNIQUES[r.mode]]
			values.append_array(r.v)
			values.append(limit(scenario))
			values.append_array(r.stages[2].counts)
			values.append_array([r.worst*100.0/TEST.size(),r.common,r.effort/10.0 if r.common else ""])
			for st in r.stages: values.append(st.successes)
			values.append(r.gap/10.0 if r.common else "")
			for risk in r.risks: values.append("%.1f"%risk if r.common else "")
			values.append(Flight.MODES[scenario])
			values.append_array(body_data(scenario))
			values.append_array([hook_n,ankle_limit])
			f.store_csv_line(PackedStringArray(values.map(func(value): return str(value))),";")
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	return ok
