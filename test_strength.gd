extends SceneTree

const C=preload("res://competition.gd")
const Params=C.Params
const R=C.Reliability
const E=C.Evaluation
const Pose=C.Pose
const Flight=C.Score.Flight
const ROOT="res://../build/"
const DIR=ROOT+"sweep/"
const FILES=["ranking","men","women"]
var samples=R.new(R.FINAL)
var errors=0

# A single force order statistic resolves every cap at this slope.
static func threshold(values):
	values.sort()
	return values[ceili(values.size()*Params.RELIABILITY_PERCENT/100.0)-1]

func force(row,tick):
	var angle=tick/10.0
	var loads=[]
	var failures=0
	var zero=0
	var total=samples.offsets.size()
	var needed=ceili(total*Params.RELIABILITY_PERCENT/100.0)
	var model=E.new(row.mu,row.mode!=0,Params.hand_limit(Params.HAND_MAX_N,row.body),row.palm,row.hook)
	for d in samples.offsets:
		var p=Pose.new(row.mode,angle,fposmod(row.yaw+d[0],360),row.h+d[1],row.lean+d[2],row.shift+d[3],row.body)
		model.mu=row.mu*d[4]
		var load=INF
		if p.rejection(model.ankle).is_empty():
			var grip=E.Balance.has_grip(p,model.mu)
			if grip and p.margin>=-1e-7:
				load=0.0
				zero+=1
				if zero>=needed: return 0.0
			elif row.mode!=0:
				if grip or R.Contact.check(p,model)!=-1:
					var trial=model.evaluate(p)
					if trial.state=="error":
						printerr("Numerical error ",row," ",tick," ",loads.size())
						return NAN
					if trial.holds: load=trial.effort
		if is_inf(load):
			failures+=1
			if failures>total-needed: return INF
		loads.append(load)
	return threshold(loads)

func curve(row,step,cache):
	var values=[]
	# Increasing the cap cannot invalidate any earlier successful degree.
	var last=-1
	var max_tick=Params.MAX_SLOPE_DEG*10
	for base in range(Params.HAND_MIN_N,Params.HAND_MAX_N+1,Params.HAND_STEP_N):
		var cap=Params.hand_limit(base,row.body)
		var tick=last+1
		while tick<=max_tick:
			var end=mini(ceili(float(tick)/step)*step,max_tick)
			if not cache.has(end): cache[end]=force(row,end)
			if is_nan(cache[end]): return []
			if cache[end]>cap:
				while tick<end:
					if not cache.has(tick): cache[tick]=force(row,tick)
					if is_nan(cache[tick]): return []
					if cache[tick]>cap: break
					tick+=1
				break
			tick=end+1
		last=tick-1
		values.append(last)
	return values

func work(row):
	var cache={}
	var coarse=curve(row,10,cache)
	var fine=curve(row,5,cache)
	if coarse.is_empty() or fine.is_empty(): return false
	var delta=0
	for i in fine.size():
		if (fine[i]<0)!=(coarse[i]<0): return false
		delta=maxi(delta,absi(fine[i]-coarse[i]))
	var index=(Params.HAND_BASE_N-Params.HAND_MIN_N)/Params.HAND_STEP_N
	if delta>1 or coarse[index]!=row.ref:
		printerr("Grid mismatch ",row," ",coarse[index]," ",delta)
		return false
	row.curve=coarse
	row.fine=fine
	row.delta=delta
	return true

func rows():
	var out=[]
	for body in FILES.size():
		var f=FileAccess.open(ROOT+FILES[body]+".csv",FileAccess.READ)
		if not f: return []
		var header=f.get_csv_line(";")
		if header.size()!=33: return []
		for i in 15:
			var v=f.get_csv_line(";")
			if v.size()!=header.size() or v[-1]!=C.VERSION or v[22].to_float()!=Params.HAND_BASE_N or v[27].to_float()!=Params.ANKLE_DEFAULT_DEG: return []
			var site=C.NAMES.find(v[2])
			var mode=site if site<2 else (2 if v[3].ends_with("спереди") else 3)
			var g=i%3
			if site<0 or v[9]!=Params.WEATHER[g].name or v[11]=="": return []
			out.append({"body":body,"site":site,"mode":mode,"g":g,"yaw":v[4].to_int(),"h":v[17].to_int(),"lean":v[18].to_int(),"shift":v[19].to_int(),
				"hook":v[24].to_float(),"mu":v[25].to_float(),"palm":v[26].to_float(),"ref":roundi(v[11].to_float()*10)})
	return out

func _init():
	call_deferred("run")

func run():
	var inputs=rows()
	var values=[1.,2.,3.,4.,5.,6.,7.,8.,9.,INF]
	if threshold(values)!=9.: errors+=1
	values[0]=INF
	if threshold(values)!=INF: errors+=1
	if inputs.size()!=45 or errors:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if "--edges" in OS.get_cmdline_user_args():
		await edges(inputs)
		quit(1 if errors else 0)
		return
	if "--sensitivity" in OS.get_cmdline_user_args():
		await sensitivity(inputs)
		print("Sensitivity failures ",errors)
		quit(1 if errors else 0)
		return
	var jobs={}
	var start=Time.get_ticks_msec()
	for row in inputs:
		var path=DIR+"%d-%d-%d.json"%[row.body,row.site,row.g]
		var task=func():
			if not work(row): return
			var file=FileAccess.open(path,FileAccess.WRITE)
			if not file: return
			file.store_string(JSON.stringify(row))
			file.flush()
			row.ok=file.get_error()==OK
		jobs[WorkerThreadPool.add_task(task)]=row
	while not jobs.is_empty():
		for job in jobs.keys():
			if not WorkerThreadPool.is_task_completed(job): continue
			WorkerThreadPool.wait_for_task_completion(job)
			var row=jobs[job]
			if not row.get("ok",false): errors+=1
			jobs.erase(job)
			print(45-jobs.size()," ",row.body," ",row.site," ",row.g," ms ",Time.get_ticks_msec()-start," errors ",errors)
		await create_timer(0.2).timeout
	if not errors: await sensitivity(inputs)
	if not errors: await edges(inputs)
	print("Sweep failures ",errors)
	quit(1 if errors else 0)

const SCENARIOS=["base","ankle35","ankle45","palm0","palm1","hook0","hook175","hook350","grip50","mu15","mu30","mu50","mu70","mu80","load50","load90","jet10","jet-10"]

func scenario(row,name):
	var item=row.duplicate()
	item.base=Params.HAND_BASE_N
	item.ankle=Params.ANKLE_DEFAULT_DEG
	if name.begins_with("ankle"): item.ankle=int(name.substr(5))
	if name.begins_with("mu"): item.mu=float(name.substr(2))/100.0
	if item.mode>=2:
		if name.begins_with("palm"): item.palm=float(name.substr(4))
		if name.begins_with("hook"): item.hook=float(name.substr(4))
	if name=="grip50" and item.mode==1: item.base*=0.5
	return item

func evaluate_case(r):
	var model=E.new(r.mu,r.mode!=0,Params.hand_limit(r.base,r.body),r.palm,r.hook,r.ankle)
	var p=Pose.new(r.mode,0,r.yaw,r.h,r.lean,r.shift,r.body)
	var result=samples.competition_range(p,model)
	if result.cause=="error": return
	r.reliable=result.last_ok
	r.points=[]
	if r.reliable!=null:
		for angle in range(int(r.reliable)+1):
			p=Pose.new(r.mode,angle,r.yaw,r.h,r.lean,r.shift,r.body)
			var trial=model.evaluate(p)
			if trial.state=="error": return
			if not trial.holds:
				r.points.append([])
				continue
			var w=Params.WEATHER[r.g]
			var m=C.Score.sample(p,trial,w)
			var scores=C.Score.breakdown(m,r.body,model.limit)
			var points=[scores.total]
			for weight in [50,90]:
				points.append(weight*scores.load/Params.RESERVE_POINTS+(100-weight)*scores.shoes/Params.SHOE_POINTS)
			var flight=Flight.new(p,r.mode,w)
			for offset in [10,-10]:
				m.male=Flight.count_hits(flight.jets(Flight.OFFSET[0],Flight.ANGLE[0]+offset))
				m.female=Flight.count_hits(flight.jets(Flight.OFFSET[1],Flight.ANGLE[1]+offset))
				points.append(C.Score.points(m,r.body,model.limit))
			r.points.append(points)
	r.ok=true

func sensitivity(inputs):
	var jobs={}
	var cases={}
	var sets={}
	for name in SCENARIOS:
		sets[name]=[]
		for row in inputs:
			var r=scenario(row,name)
			var key=str([r.body,r.mode,r.yaw,r.h,r.lean,r.shift,r.mu,r.palm,r.hook,r.ankle,r.base,r.g])
			if not cases.has(key):
				cases[key]=r
				jobs[WorkerThreadPool.add_task(evaluate_case.bind(r))]=r
			sets[name].append(cases[key])
	var probes=[]
	for row in inputs:
		if row.site!=4 or row.g!=2: continue
		for base in [150,350,550]:
			for hook in [0.0,87.5,175.0,262.5,350.0]:
				var r=scenario(row,"base")
				r.base=base
				r.hook=hook
				jobs[WorkerThreadPool.add_task(evaluate_case.bind(r))]=r
				probes.append(r)
	print("Sensitivity jobs ",jobs.size())
	while not jobs.is_empty():
		for job in jobs.keys():
			if not WorkerThreadPool.is_task_completed(job): continue
			WorkerThreadPool.wait_for_task_completion(job)
			var r=jobs[job]
			if not r.get("ok",false):
				printerr("Sensitivity failed ",r.body," ",r.site," ",r.g," ",r.base," ",r.hook," ",r.mu," ",r.palm)
				errors+=1
			jobs.erase(job)
			if jobs.size()%20==0: print("Remaining ",jobs.size())
		await create_timer(0.25).timeout
	if errors: return
	var results=[]
	for name in SCENARIOS:
		var col=maxi(0,SCENARIOS.find(name)-SCENARIOS.find("load50")+1)
		for body in FILES.size():
			var entries=[]
			for i in 5:
				var pos=body*15+i*3
				var row=inputs[pos]
				var id=(row.site if row.site<2 else 2*(row.site-1)+row.mode-2)*C.DIRECTIONS.size()+C.DIRECTIONS.find(row.yaw)
				entries.append({"id":id,"site":row.site,"cases":sets[name].slice(pos,pos+3)})
			for weather in [-1,0,1,2]:
				for item in C.rank(entries,col,weather):
					results.append([name,body,weather,item.site,item.place,item.reliable,item.score])
	var data={"places":results,"probes":probes.map(func(r): return [r.body,r.base,r.hook,r.reliable])}
	var f=FileAccess.open(DIR+"sensitivity.json",FileAccess.WRITE)
	if not f:
		errors+=1
		return
	f.store_string(JSON.stringify(data))
	f.flush()
	if f.get_error()!=OK: errors+=1

func edge_job(tree,rock,base,out):
	var cap=Params.hand_limit(base,tree.body)
	var model=E.new(tree.mu,true,cap,tree.palm)
	var target=samples.competition_range(Pose.new(1,0,tree.yaw,tree.h,tree.lean,tree.shift,tree.body),model)
	if target.cause=="error": return
	out.tree=target.last_ok
	out.ticks={}
	if out.tree!=null:
		var pose=Pose.new(rock.mode,0,rock.yaw,rock.h,rock.lean,rock.shift,rock.body)
		var limit=roundi((out.tree-Params.SLOPE_TIE_DEG)*E.TICKS)
		# Extra hook only enlarges the feasible set for fixed pose and common trials.
		var low=-1
		var high=101
		while low+1<high:
			var mid=(low+high)/2
			model.hook=mid/100.0*Params.HOOK_MAX_N
			var result=samples.competition_range(pose,model)
			if result.cause=="error": return
			out.ticks[mid]=result.last_ok
			if result.last_ok!=null and roundi(result.last_ok*E.TICKS)>=limit: high=mid
			else: low=mid
		out.percent=high if high<=100 else null
	out.ok=true

func edges(inputs):
	var jobs={}
	var records=[]
	for body in FILES.size():
		var pair=inputs.filter(func(r): return r.body==body and r.g==2)
		var tree=pair.filter(func(r): return r.site==1)[0]
		var rock=pair.filter(func(r): return r.site==4)[0]
		for base in [150,350,550]:
			var out={"body":body,"base":base}
			records.append(out)
			jobs[WorkerThreadPool.add_task(edge_job.bind(tree,rock,base,out))]=out
	while not jobs.is_empty():
		for job in jobs.keys():
			if not WorkerThreadPool.is_task_completed(job): continue
			WorkerThreadPool.wait_for_task_completion(job)
			var r=jobs[job]
			print("Hook ",r)
			if not r.get("ok",false): errors+=1
			jobs.erase(job)
		await create_timer(0.25).timeout
	if errors: return
	var file=FileAccess.open(DIR+"edges.json",FileAccess.WRITE)
	if not file:
		errors+=1
		return
	file.store_string(JSON.stringify(records))
	file.flush()
	if file.get_error()!=OK: errors+=1
