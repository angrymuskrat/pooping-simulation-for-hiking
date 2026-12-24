extends SceneTree

# The minimum support force is independent of the user's strength.
# Cache that solution, never the chosen pose, score or pass/fail decision.
class SweepSeries extends "res://series.gd":
	var solutions={}
	var scenery={}

	func measure(mode,v,slope,wet,hands):
		var key=str([body,mode,v,slope,wet,hands])
		if not solutions.has(key):
			var result=super.measure(mode,v,slope,wet,hands)
			solutions[key]=result.duplicate()
			return result
		checks+=1
		var r=solutions[key].duplicate()
		if r.has("hands"):
			r.state="ok" if r.hands<=limit(body) else "limit"
			r.reason=REASONS[r.state]
		return r

	func enrich(result,p,mode,v,slope,wet):
		var key=str([body,mode,v,slope,wet])
		if not scenery.has(key):
			var metrics={}
			super.enrich(metrics,p,mode,v,slope,wet)
			scenery[key]=metrics
		result.merge(scenery[key])

func _init():
	var solutions={}
	var scenery={}
	var dir="res://../build/strength/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var caps=[10,350,100,200,500,750]
	for n in range(10,751,10):
		if not n in caps: caps.append(n)
	for n in caps:
		var s=SweepSeries.new(n)
		s.solutions=solutions
		s.scenery=scenery
		while not s.tick(500000): pass
		if s.errors or s.checks!=22560:
			printerr("Incomplete series ",n," ",s.errors)
			quit(1)
			return
		for i in [1,2]:
			s.profile=i
			s.finish()
			var path=dir+str(n)+"-"+str(i)
			if not s.save_summary(path+".csv") or not s.save_csv(path+"-trials.csv"):
				printerr("Export failed ",path)
				quit(1)
				return
		print("Base ",n," N, checks ",s.checks," / ",solutions.size()," unique inputs")
	print("PASS ",caps.size()," full series")
	quit()
