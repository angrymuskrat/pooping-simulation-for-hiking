extends RefCounted
const Evaluation=preload("res://evaluation.gd")
const Params=preload("res://parameters.gd")

const Score=preload("res://score.gd")
const Assessment=preload("res://assessment.gd")
const Pose = preload("res://pose.gd")
# Pose vector: heading (degrees), height (cm), lean (degrees), shift (cm).
const STEPS = [[15,4,6,3],[5,2,3,2],[1,1,1,1]]
const SHORTLIST=3
const MARGIN_DEG=1.0
var slope:float
var mu:float
var weather
var cap:float
var enabled:bool
var fixed:bool
var best = []
var baseline = []
var checked = 0
var mode = 0
var worker=Thread.new()
var selection=Assessment.new(Assessment.SELECTION)
var final=Assessment.new()
var model
var mutex=Mutex.new()
var cancelled=false
var phase=""
var numeric_errors = 0

var palm_mu:float
var hook_n:float
var ankle_limit:float
var body=0
var scenario=0
func _init(angle,ground,limit,hands,lock_heading,current,start,profile=0,hook=0.0,ankle=Params.ANKLE_DEFAULT_DEG,no_stream=false):
	scenario=3 if no_stream else profile
	ankle_limit=ankle
	weather=ground
	palm_mu=ground.palm
	hook_n=hook
	body=profile
	slope=angle
	mu=ground.mu
	cap=Params.hand_limit(limit,body)
	enabled=hands
	fixed=lock_heading
	model=Evaluation.new(mu,enabled,cap,palm_mu,hook_n,ankle_limit)
	for i in 4:
		var v=[int(start[0]),Pose.PRESETS[i][0],Pose.PRESETS[i][1],0]
		if current==i: v=start.map(func(x): return int(x))
		var base=current_pose(i,v)
		baseline.append(base)
		best.append(base)

static func winner(group):
	var highest=null
	for entry in group:
		if entry.score==null or entry.reliable==null: continue
		if highest==null or entry.reliable>highest: highest=entry.reliable
	var chosen=null
	for entry in group:
		if entry.score==null: continue
		if highest!=null and (entry.reliable==null or roundi((highest-entry.reliable)*Evaluation.TICKS)>Params.SLOPE_TIE_DEG*Evaluation.TICKS): continue
		if chosen==null or (highest!=null and entry.score>chosen.score): chosen=entry
	return chosen

func grid(original):
	var queue=[]
	var angles=[original[0]]
	if not fixed:
		for a in range(0,360,45):
			if a!=original[0]: angles.append(a)
	for a in angles:
		queue.append([a,original[1],original[2],original[3]])
		queue.append([a,Pose.PRESETS[mode][0],Pose.PRESETS[mode][1],0])
		for h in [38,46,54,62,68]:
			for lean in [0,15,30,45,55]:
				for shift in [-10,0,10]:
					queue.append([a,h,lean,shift])

	return queue

func neighbors(center,step):
	var queue=[]
	for axis in range(1 if fixed else 0,4):
		for sign_value in [-1,1]:
			var v=center.duplicate()
			v[axis]+=step[axis]*sign_value
			if axis==0: v[0]=posmod(int(v[0]),360)
			if v[1]>=36 and v[1]<=68 and v[2]>=-5 and v[2]<=55 and abs(v[3])<=12:
				queue.append(v)

	return queue

func pose_at(i,v):
	return Pose.new(i,slope,v[0],v[1],v[2],v[3],body)

func current_pose(i,v):
	var p=pose_at(i,v)
	var r=model.evaluate(p)
	var entry={"v":v,"score":null,"reliable":null,"nominal":null,"error":r.state=="error"}
	if r.holds:
		entry.merge(Score.sample(p,r,weather))
		entry.score=Score.points(entry,scenario,cap)
	return entry

func evaluate(i,v):
	var entry=current_pose(i,v)
	if entry.score!=null:
		var result=model.continuous_range(pose_at(i,v))
		entry.nominal=result.boundary
		entry.error=result.cause=="error"
	return entry

func progress():
	mutex.lock()
	var result=[phase,checked,cancelled]
	mutex.unlock()
	return result

func update_progress(label,count=0):
	mutex.lock()
	phase=label
	checked+=count
	mutex.unlock()

func cancel():
	mutex.lock()
	cancelled=true
	mutex.unlock()
	selection.cancel()
	final.cancel()

func finish_worker():
	if worker.is_started(): worker.wait_to_finish()

func tick():
	if mode==4: return true
	if worker.is_started():
		if worker.is_alive(): return false
		var result=worker.wait_to_finish()
		baseline[mode]=result.base
		best[mode]=result.chosen
		numeric_errors+=result.errors
		mode+=1
	if mode<4 and worker.start(search_mode.bind(mode,baseline[mode].v))!=OK:
		numeric_errors+=1
		best[mode].error=true
		mode+=1
	return mode==4

func assess(entry,i,batch):
	var r=batch.assess(pose_at(i,entry.v),model)
	entry.error=r.cause=="error"
	entry.reliable=r.last_ok
	entry.samples=batch.offsets.size()
	return not entry.error

static func higher_limit(a,b):
	if a.nominal==b.nominal: return a.score>b.score
	if b.nominal==null: return true
	return a.nominal!=null and a.nominal>b.nominal

func shortlist(i,queue,seen,amount,result):
	var vectors=[]
	for v in queue:
		if seen.has(v): continue
		seen[v]=true
		vectors.append(v)
	if vectors.is_empty(): return []
	var entries=[]
	entries.resize(vectors.size())
	var work=func(j):
		if not progress()[2]: entries[j]=evaluate(i,vectors[j])
	var id=WorkerThreadPool.add_group_task(work,vectors.size(),Assessment.WORKERS)
	WorkerThreadPool.wait_for_group_task_completion(id)
	if progress()[2]: return []
	update_progress("Отбор",vectors.size())
	var eligible=[]
	for entry in entries:
		if entry.error: result.errors+=1
		elif entry.score!=null: eligible.append(entry)
	if eligible.is_empty(): return []
	eligible.sort_custom(higher_limit)
	var highest=eligible[0].nominal
	if highest!=null:
		eligible=eligible.filter(func(r): return r.nominal!=null and highest-r.nominal<=MARGIN_DEG)
	return eligible.slice(0,amount)

func search_mode(i,original):
	var base=evaluate(i,original)
	var result={"base":base,"chosen":base,"errors":0}
	if base.error:
		result.errors+=1
		return result
	var seen={}
	seen[original]=true
	var pool=[]
	var queue=grid(original)
	for stage in STEPS.size()+1:
		update_progress("Сетка" if stage==0 else "Уточнение",1 if stage==0 else 0)
		var candidates=shortlist(i,queue,seen,SHORTLIST if stage==0 else 1,result)
		if stage==0 and base.score!=null: candidates.push_front(base.duplicate())
		for entry in candidates:
			if progress()[2]: return result
			if assess(entry,i,selection):
				pool.append(entry)
			else:
				result.errors+=1
		var center=winner(pool)
		if center==null or stage==STEPS.size(): break
		queue=neighbors(center.v,STEPS[stage])
	if progress()[2]: return result
	update_progress("Проверка")
	if base.score!=null and not assess(base,i,final):
		result.errors+=1
		return result
	var finalist=winner(pool)
	if finalist!=null and finalist.v!=original and not progress()[2]:
		if assess(finalist,i,final): result.chosen=winner([base,finalist])
		else: result.errors+=1
	if result.chosen.score==null and result.errors: result.chosen.error=true
	return result
