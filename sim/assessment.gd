extends "res://reliability.gd"

const BATCH=10
const WORKERS=10
var cancelled=Semaphore.new()
var ready=Semaphore.new()
var nominal={}
var thread=Thread.new()

func _init(stage=FINAL):
	super(stage)

func start(p,model):
	return thread.start(compute.bind(p,model))

func compute(p,model):
	var tenths=[]
	nominal=Evaluation.scan(func(angle):
		if cancelled.try_wait(): return {"state":"error","holds":false,"cause":"error"}
		if angle is int: return model.at_slope(p,angle,true)
		var tick=angle*Evaluation.TICKS
		if tick!=round(tick): return model.at_slope(p,angle,true)
		if tenths.is_empty():
			tenths.resize(Evaluation.TICKS-1)
			var start=floorf(angle)
			var work=func(i):
				tenths[i]=model.at_slope(p,start+float(i+1)/Evaluation.TICKS,true)
			var id=WorkerThreadPool.add_group_task(work,tenths.size())
			WorkerThreadPool.wait_for_group_task_completion(id)
		return tenths[roundi(tick)%Evaluation.TICKS-1])
	ready.post()
	if nominal.cause=="error": return nominal
	return assess(p,model)

func cancel():
	cancelled.post()

func at_slope(p,model,angle:float) -> Dictionary:
	if cancelled.try_wait(): return {"state":"error","holds":false,"cause":"error"}
	var counts=[]
	counts.resize(ceili(float(offsets.size())/BATCH))
	var work=func(i):
		var r=count_trials(p,model,angle,i*BATCH,mini((i+1)*BATCH,offsets.size()))
		counts[i]=r.get("successes",-1)
	var id=WorkerThreadPool.add_group_task(work,counts.size(),WORKERS)
	WorkerThreadPool.wait_for_group_task_completion(id)
	var successes=0
	for n in counts:
		if n<0: return {"state":"error","holds":false,"cause":"error"}
		successes+=n
	return summary(successes,offsets.size())
