extends RefCounted

const Pose=preload("res://pose.gd")
const Flight=preload("res://flight.gd")
var profile=0
var flight_cache={}
var sight=preload("res://sight.gd").new()
var visibility_cache={}
const Balance=preload("res://balance.gd")
const Optimizer=preload("res://optimizer.gd")
const TRAIN=[1,9,15,21,29]
const TEST=[0,2,4,6,8,10,12,14,16,18,20,22,24,26,28,30]
const MU=[0.70,0.30]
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
var training_best={}
var finalists=[]
var tuned=[]
var books=[[],[],[],[]]
var rankings=[]
var extra_checks=0
var body=0
func limit(i):
	return cap*Pose.ARM[i if i<3 else 0]

var total=60*(28*TRAIN.size()*2+3*TEST.size()*2)

func _init(limit):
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
	training_best={}
	finalists=[]
	tuned=[]

func measure(mode,v,slope,wet,hands):
	checks+=1
	var p=Pose.new(mode,slope,v[0],v[1],v[2],v[3],body)
	var issue=Optimizer.exclusion(p,mode)
	if issue!="": return {"state":"invalid","reason":issue}
	var r=Balance.solve(p,mode,MU[wet],hands)
	if r.state=="error": errors+=1
	if r.state!="ok": return {"state":r.state,"reason":REASONS[r.state]}
	var state="ok" if r.effort<=limit(body) else "limit"
	var result={"state":state,"reason":REASONS[state],"hands":r.effort,
		"left":p.trunk_thigh(0),"right":p.trunk_thigh(1),"gap":p.squat_gap(),
		"knee":r.knees.max(),"hip":r.hips.max(),"elbow":r.elbows.max()}
	if slope in TEST: enrich(result,p,mode,v,slope,wet)
	return result

func enrich(result,p,mode,v,slope,wet):
	var id=str([mode,v,slope])
	if not visibility_cache.has(id):
		var data=sight.sample(p,mode,v[0])
		visibility_cache[id]={"view":data.view,"privacy":data.privacy,"seen":data.seen}
	result.merge(visibility_cache[id])
	# Flight depends on the hip, shoe frame and support, independent of trunk lean.
	var key=str([mode,v[0],v[1],v[3],slope,wet])
	if not flight_cache.has(key):
		flight_cache[key]=Flight.new(p,mode,bool(wet)).summary()
	result.merge(flight_cache[key])

func tune(mode,trial):
	var v=trial.v
	var scores=[0.0,0.0]
	for i in trial.trials.size():
		var r=trial.trials[i]
		if r.state!="ok": continue
		var slope=TRAIN[i%TRAIN.size()]
		var p=Pose.new(mode,slope,v[0],v[1],v[2],v[3],body)
		enrich(r,p,mode,v,slope,i/TRAIN.size())
		var joints=Pose.joint_cost(body,r.knee,r.hip,r.elbow)
		var base=0.8*quality(r.hands,limit(body),r.gap,r.view,r.privacy)+20-10*joints
		for j in 2:
			scores[j]+=base-(10*r.cargo+5*r.roll+5*[r.male,r.female][j])/float(Flight.N)
	for j in 2:
		if tuned.size()<=j: tuned.append({"v":v,"score":scores[j]})
		elif scores[j]>tuned[j].score: tuned[j]={"v":v,"score":scores[j]}

func validate_pose(mode,v,base):
	var stages=[base,run_set(mode,v,TEST,false),run_set(mode,v,TEST,mode!=0)]
	var final=stages[2]
	return {"id":current,"mode":mode,"v":v,"stages":stages,"worst":final.worst,"successes":final.successes}

func run_set(mode,v,angles,hands):
	var trials=[]
	var counts=[0,0]
	var cost=0.0
	for wet in 2:
		for slope in angles:
			var r=measure(mode,v,slope,wet,hands)
			trials.append(r)
			if r.state=="ok":
				counts[wet]+=1
				cost+=Pose.joint_cost(body,r.knee,r.hip,r.elbow)+0.20*r.hands/limit(body)
	var successes=counts[0]+counts[1]
	return {"v":v,"trials":trials,"counts":counts,"worst":counts.min(),"successes":successes,
		"cost":cost/maxi(1,successes)}

static func better(a,b):
	if b.is_empty(): return true
	if a.worst!=b.worst: return a.worst>b.worst
	if a.successes!=b.successes: return a.successes>b.successes
	return a.cost<b.cost

func tick(usec=6500):
	var end=Time.get_ticks_usec()+usec
	while not done and Time.get_ticks_usec()<end:
		var mode=current/5
		if not candidates.is_empty():
			var v=candidates.pop_front()
			var trial=run_set(mode,v,TRAIN,mode!=0)
			if better(trial,training_best):
				if training_best.is_empty() or trial.worst!=training_best.worst or trial.successes!=training_best.successes:
					finalists.clear()
				training_best=trial
			if trial.worst==training_best.worst and trial.successes==training_best.successes:
				finalists.append(trial)
			continue
		if body and not finalists.is_empty():
			tune(mode,finalists.pop_back())
			continue
		var chosen=training_best.v
		var base=run_set(mode,[chosen[0],Pose.PRESETS[mode][0],Pose.PRESETS[mode][1],0],TEST,false)
		if body: chosen=tuned[body-1].v
		var row=validate_pose(mode,chosen,base)
		books[body].append(row)
		if body==0: books[3].append(row.duplicate())
		current+=1
		if current==20 and body<2:
			body+=1
			current=0
			visibility_cache.clear()
			flight_cache.clear()
		if current==20:
			done=true
			if errors==0:
				for j in 4: rankings.append(rank_book(books[j],j))
				finish()
		else: prepare()
	return done

static func quality(hands,limit,gap,panorama,privacy):
	return 35*(1-hands/limit)+25*maxf(0,1-gap/90.0)+0.20*(panorama+privacy)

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
		var panorama=0.0
		var privacy=0.0
		var counts=[0,0,0,0]
		var common=0
		for i in 2*TEST.size():
			var shared=true
			for other in rows:
				if row.worst==other.worst and row.successes==other.successes and other.stages[2].trials[i].state!="ok":
					shared=false
					break
			if shared:
				common+=1
				effort+=row.stages[2].trials[i].hands
				gap+=row.stages[2].trials[i].gap
				panorama+=row.stages[2].trials[i].view
				privacy+=row.stages[2].trials[i].privacy
				var trial=row.stages[2].trials[i]
				counts[0]+=trial.cargo
				counts[1]+=trial.roll
				counts[2]+=trial.male
				counts[3]+=trial.female
		row.effort=roundi(10*effort/maxi(1,common)) if common else -1
		row.common=common
		row.gap=roundi(10*gap/maxi(1,common)) if common else -1
		row.view=panorama/maxi(1,common)
		row.privacy=privacy/maxi(1,common)
		row.risks=counts.map(func(c): return 100.0*c/maxi(1,common*Flight.N))
		var jet=[(row.risks[2]+row.risks[3])/2,row.risks[2],row.risks[3],0.0][profile]
		row.jet=jet
		var penalty=0.1*row.risks[0]+0.05*(row.risks[1]+jet)
		row.quality=roundi(10*(0.8*quality(effort/common,limit(profile),gap/common,row.view,row.privacy)+20-penalty)) if common else -1
		row.key=row.worst*1000000+row.successes*10000+row.quality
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

static func first_failure(stage,wet):
	for i in TEST.size():
		if stage.trials[wet*TEST.size()+i].state!="ok": return TEST[i]
	return -1

func body_data(i):
	if i not in [1,2]: return ["",75,"",1,1]
	return [Pose.HEIGHT[i],Pose.KG[i],Pose.BREADTH[i],Pose.ARM[i],Pose.LEG[i]]

func save_csv(path):
	if not done or errors: return false
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f: return false
	f.store_string("\uFEFF")
	f.store_csv_line(["Место среди 20","Локация","Поза","Этап","Руки включены","Лимит Н","Грунт","Трение","Уклон","Разворот","Высота см","Наклон","Смещение см","Итог","Усилие Н","Колено Нм","Таз Нм","Локоть Нм","Корпус-бедро Л °","Корпус-бедро П °","Отклонение от 22.5°","Панорама %","Приватность %","Точек с видимостью из 9","Груз на обуви из 9","Скат от 25 см из 9","Струя М на обуви из 9","Струя Ж на обуви из 9","Режим","Рост мм","Масса кг","Ширина бёдер мм","Сила рук ×","Сила ног ×"],";")
	for n in rows.size():
		var row=rows[n]
		for s in 3:
			var st=row.stages[s]
			for i in st.trials.size():
				var wet=i/TEST.size()
				var r=st.trials[i]
				var values=[place(rows,n),SITES[row.mode],TECHNIQUES[row.mode],STAGES[s] if row.mode or s!=2 else "Подбор без опоры",int(s==2 and row.mode!=0),limit(profile),["Сухо","Мокро"][wet],MU[wet],TEST[i%TEST.size()]]
				values.append_array(st.v)
				values.append(r.reason)
				for k in ["hands","knee","hip","elbow","left","right","gap","view","privacy","seen","cargo","roll","male","female"]:
					values.append("%.3f"%r[k] if r.has(k) else "")
				values.append(Flight.MODES[profile])
				values.append_array(body_data(profile))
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
	f.store_csv_line(["Раздел","Место","Локация","Поза","Разворот","Высота см","Наклон","Смещение см","Лимит Н","Сухо из 16","Мокро из 16","Худший грунт %","Общих испытаний","Среднее усилие Н","Исходная без рук из 32","Подбор без рук из 32","Итог из 32","Среднее отклонение от 22.5°","Панорама %","Приватность %","Баллы из 100","Груз на обуви %","Скат от 25 см %","Струя М на обуви %","Струя Ж на обуви %","Режим","Рост мм","Масса кг","Ширина бёдер мм","Сила рук ×","Сила ног ×"],";")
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
			values.append_array(["%.1f"%r.view,"%.1f"%r.privacy,r.quality/10.0] if r.common else ["","",""])
			for risk in r.risks: values.append("%.1f"%risk if r.common else "")
			values.append(Flight.MODES[scenario])
			values.append_array(body_data(scenario))
			f.store_csv_line(PackedStringArray(values.map(func(value): return str(value))),";")
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	return ok
