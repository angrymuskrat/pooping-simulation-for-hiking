extends RefCounted

const Params=preload("res://parameters.gd")
const Pose=preload("res://pose.gd")
const Evaluation=preload("res://evaluation.gd")
const Reliability=preload("res://reliability.gd")
const Score=preload("res://score.gd")
const VERSION="2.0"
const NAMES=["Открытый склон","Берёза","Гладкий валун","Шершавый валун","Валун с выемками"]
const PROFILES=["База","М","Ж","Без струи"]
const DIRECTIONS=[0,45,90,135,180]
const BAND=1.0
const WORKERS=10
const TECHNIQUES=8
const REASONS={"geometry":"геометрия позы","ankle":"голеностоп","limit":"лимит рук",
	"edge":"край опоры","slip":"скольжение","both":"скольжение и край","error":"ошибка расчёта","":"нет отказа"}

var grounds=Params.WEATHER
var cap:float
var ankle_limit:float
var selection=Reliability.new(Reliability.SELECTION)
var final=Reliability.new(Reliability.FINAL)
var total=TECHNIQUES*DIRECTIONS.size()*Params.WEATHER.size()*Pose.KG.size()
var results=[]
var jobs={}
var stopped=Semaphore.new()
var checks=0
var pending=[]
var errors=0
var done=false
var rankings=[]
var profile=0

func _init(base,ankle=Params.ANKLE_DEFAULT_DEG):
	cap=base
	ankle_limit=ankle
	results.resize(total)
	for i in total:
		var r=settings(i)
		if r.site>2: continue
		var indices=[i]
		if r.site==2:
			for step in [1,2]: indices.append(i+step*2*DIRECTIONS.size()*grounds.size())
		pending.append(indices)
	pending.sort_custom(func(a,b):
		var x=settings(a[0])
		var y=settings(b[0])
		if x.mode!=y.mode: return x.mode<y.mode
		return x.g<y.g)

func limit(body):
	return Params.hand_limit(cap,body if body<3 else 0)

func settings(index):
	var g=index%grounds.size()
	var id=index/grounds.size()%(TECHNIQUES*DIRECTIONS.size())
	var body=index/(grounds.size()*TECHNIQUES*DIRECTIONS.size())
	var tech=id/DIRECTIONS.size()
	var mode=tech if tech<2 else 2+tech%2
	var site=tech if tech<2 else 2+(tech-2)/2
	var hook=0.0 if site<2 else Params.HOOK_FRACTIONS[site-2]*Params.HOOK_MAX_N
	return {"id":id,"body":body,"g":g,"mode":mode,"site":site,"tech":tech,"yaw":DIRECTIONS[id%DIRECTIONS.size()],"hook":hook}

func model_for(r):
	var w=grounds[r.g]
	return Evaluation.new(w.mu,r.mode!=0,limit(r.body),w.palm,r.hook,ankle_limit)

static func pose(r,v,slope):
	return Pose.new(r.mode,slope,v[0],v[1],v[2],v[3],r.body)

static func grid(mode,yaw):
	var vectors=[[yaw,Pose.PRESETS[mode][0],Pose.PRESETS[mode][1],0]]
	for h in [40,50,60,66]:
		for lean in [10,28,46]:
			for shift in [-8,0,8]:
				var v=[yaw,h,lean,shift]
				if v not in vectors: vectors.append(v)
	return vectors

static func near(value,leader,band):
	return value!=null and roundi((leader-value)*Evaluation.TICKS)<=band*Evaluation.TICKS

func calculate(index,training,validation):
	var r=settings(index)
	var model=model_for(r)
	var best=null
	var choices=[]
	for v in grid(r.mode,r.yaw):
		if stopped.try_wait(): return null
		var nominal=model.continuous_range(pose(r,v,0))
		if nominal.cause=="error": return {"error":[index,v,"nominal",nominal.failed_at]}
		if nominal.boundary==null: continue
		choices.append({"v":v,"nominal":nominal})
		if best==null or nominal.boundary>best: best=nominal.boundary
	var leaders=[]
	var high=null
	for c in choices:
		if stopped.try_wait(): return null
		if not near(c.nominal.boundary,best,BAND): continue
		var check=selection.candidate(pose(r,c.v,0),model,training,high)
		if check.cause=="error": return {"error":[index,c.v,"selection",check.failed_at]}
		c.reliable=check.last_ok
		if high==null or (c.reliable!=null and c.reliable>high): high=c.reliable
		leaders.append(c)
	if high!=null:
		leaders=leaders.filter(func(c): return near(c.reliable,high,Params.SLOPE_TIE_DEG))
	if leaders.is_empty():
		var v=grid(r.mode,r.yaw)[0]
		leaders.append({"v":v,"nominal":model.continuous_range(pose(r,v,0))})
	var chosen=leaders[0]
	if leaders.size()>1 and high!=null:
		var scores=common_scores(r,leaders,model)
		if scores==null: return {"error":[index,"points"]}
		chosen=leaders[scores.find(scores.max())]
	var result=final.competition_range(pose(r,chosen.v,0),model,validation)
	if result.cause=="error": return {"error":[index,chosen.v,"final",result.failed_at]}
	r.v=chosen.v
	r.nominal=chosen.nominal
	r.reliable=result.last_ok
	r.stats=result.last_success
	r.points=points(r,chosen.v,r.reliable,model)
	if r.points==null: return {"error":[index,"points"]}
	return r

func points(r,v,top,model):
	var values=[]
	if top==null: return values
	for slope in range(int(top)+1):
		var p=pose(r,v,slope)
		var trial=model.evaluate(p)
		if trial.state=="error": return null
		var scores=[]
		if trial.holds:
			var metrics=Score.sample(p,trial,grounds[r.g])
			for scenario in PROFILES.size():
				scores.append(Score.points(metrics,scenario,model.limit))
		values.append(scores)
	return values

func common_scores(r,group,model):
	var rows=[]
	var top=group.map(func(c): return c.reliable).min()
	for c in group:
		var values=points(r,c.v,top,model)
		if values==null: return null
		rows.append({"reliable":c.reliable,"cases":[{"points":values}]})
	compare_points(rows,r.body,0)
	return rows.map(func(row): return row.score if row.score!=null else 0.0)

func work(indices):
	# A feasible force remains feasible as the hook limit grows. Keep the two samples separate.
	var training={} if indices.size()>1 else null
	var validation={} if indices.size()>1 else null
	for index in indices:
		results[index]=calculate(index,training,validation)
		if results[index]==null: return

func tick():
	if done: return true
	for job in jobs.keys():
		if not WorkerThreadPool.is_task_completed(job): continue
		WorkerThreadPool.wait_for_task_completion(job)
		for index in jobs[job]:
			checks+=1
			if results[index]==null or results[index].has("error"):
				errors+=1
				printerr("Series error ",index," ",results[index])
		jobs.erase(job)
	while not pending.is_empty() and jobs.size()<WORKERS:
		var indices=pending.pop_back()
		jobs[WorkerThreadPool.add_task(work.bind(indices),true)]=indices
	if checks==total:
		done=true
		if errors==0: finish()
	return done

func cancel():
	for i in jobs.size(): stopped.post()

func join():
	for id in jobs.keys(): WorkerThreadPool.wait_for_task_completion(id)
	jobs.clear()

static func compare_points(group,profile,weather):
	var sums=[]
	sums.resize(group.size())
	sums.fill(0.0)
	var count=0
	var top=group.map(func(row): return row.reliable).min()
	var indices=range(group[0].cases.size()) if weather<0 else [weather]
	for g in indices:
		for angle in range(int(top)+1):
			var valid=true
			for row in group:
				var scores=row.cases[g].points
				if angle>=scores.size() or scores[angle].is_empty():
					valid=false
					break
			if not valid: continue
			count+=1
			for i in group.size():
				sums[i]+=group[i].cases[g].points[angle][profile]
	for i in group.size():
		group[i].common=count
		group[i].score=sums[i]/count if count else null

static func rank(entries,profile,weather=-1):
	var rows=[]
	for entry in entries:
		var row=entry.duplicate()
		var angles=row.cases.map(func(c): return c.reliable)
		row.reliable=angles[weather] if weather>=0 else (null if null in angles else angles.min())
		row.merge({"place":null,"score":null,"common":0,"group":null},true)
		rows.append(row)
	rows.sort_custom(func(a,b):
		if a.reliable==b.reliable: return a.id<b.id
		return b.reliable==null or (a.reliable!=null and a.reliable>b.reliable))
	var start=0
	while start<rows.size() and rows[start].reliable!=null:
		var end=start+1
		while end<rows.size() and near(rows[end].reliable,rows[start].reliable,Params.SLOPE_TIE_DEG): end+=1
		var group=rows.slice(start,end)
		if group.size()>1:
			compare_points(group,profile,weather)
			group.sort_custom(func(a,b):
				if a.score!=b.score: return a.score>b.score
				if a.reliable!=b.reliable: return a.reliable>b.reliable
				return a.id<b.id)
		for j in group.size():
			var row=group[j]
			row.group=start+1
			row.place=group[j-1].place if j>0 and row.score==group[j-1].score else start+j+1
			rows[start+j]=row
		start=end
	return rows

static func ranked_set(entries,profile):
	var rows=rank(entries,profile)
	var by_id={}
	for row in rows:
		row.weather=[]
		by_id[row.id]=row
	for g in Params.WEATHER.size():
		for item in rank(entries,profile,g):
			by_id[item.id].weather.append(item)
	return rows

static func representatives(rows,key):
	var best={}
	for row in rows:
		if not best.has(row[key]): best[row[key]]=row
	return best.values()

func finish():
	for scenario in PROFILES.size():
		var body=0 if scenario==3 else scenario
		var entries=[]
		for id in TECHNIQUES*DIRECTIONS.size():
			var first=(body*TECHNIQUES*DIRECTIONS.size()+id)*grounds.size()
			var c=results[first]
			entries.append({"id":id,"site":c.site,"tech":c.tech,"yaw":c.yaw,"cases":results.slice(first,first+grounds.size())})
		var rows=ranked_set(entries,scenario)
		var poses=ranked_set(representatives(rows,"tech"),scenario)
		var sites=ranked_set(representatives(poses,"site"),scenario)
		rankings.append({"rows":rows,"poses":poses,"sites":sites})

static func title(c):
	if c.mode<2: return NAMES[c.site]
	return NAMES[c.site]+(" · спереди" if c.mode==2 else " · сзади")

func save_csv(path,scenario=-1):
	return write_table(path,profile if scenario<0 else scenario,false)

func save_summary(path,scenario=-1):
	return write_table(path,profile if scenario<0 else scenario,true)

func write_table(path,scenario,summary):
	if not done or errors: return false
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f: return false
	f.store_string("\uFEFF")
	var header=["Раздел","Место","Локация","Техника","Разворот °","Худший надёжный °","Группа","Балл в группе","Общих испытаний",
		"Погода","Место по погоде","Надёжный °","Предельный °","Первый отказ","Группа по погоде","Балл по погоде","Общих по погоде",
		"Высота см","Наклон °","Смещение см","Профиль","Масса кг","База Н","Лимит Н","Зацеп Н","Трение подошв","Трение ладоней","Голеностоп °",
		"Порог %","Проб отбора","Проб проверки","Успехов на надёжной точке","Версия модели"]
	f.store_csv_line(PackedStringArray(header),";")
	var book=rankings[scenario]
	for key in (["sites","poses","rows"] if summary else ["rows"]):
		for row in book[key]:
			for c in row.cases:
				var rank_g=row.weather[c.g]
				var w=grounds[c.g]
				var section={"sites":"Локации","poses":"Техники","rows":"Все варианты"}[key]
				var values=[section,row.place,NAMES[c.site],title(c),row.yaw,row.reliable,row.group,row.score,row.common,
					w.name,rank_g.place,c.reliable,c.nominal.boundary,REASONS[c.nominal.cause],rank_g.group,rank_g.score,rank_g.common,
					c.v[1],c.v[2],c.v[3],PROFILES[scenario],Pose.KG[c.body],cap,limit(scenario),c.hook,w.mu,w.palm,ankle_limit,
					Params.RELIABILITY_PERCENT,Params.SELECTION_COUNT,Params.FINAL_COUNT,c.stats.successes if c.stats!=null else null,VERSION]
				f.store_csv_line(PackedStringArray(values.map(func(x): return "" if x==null else str(x))),";")
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	return ok
