extends SceneTree
const Opt=preload("res://optimizer.gd")
func _init():
	var errors=0
	for setup in [[8,0.3,350,true,false],[25,0.3,350,true,false],[10,0.7,100,true,true],[15,0.7,350,false,false],[25,0.3,10,true,false]]:
		var start=Time.get_ticks_msec()
		var opt=Opt.new(setup[0],setup[1],setup[2],setup[3],setup[4],1,[90,46,12,0])
		while not opt.tick(100000): pass
		print(setup," ms=",Time.get_ticks_msec()-start," errors=",opt.numeric_errors," checked=",opt.checked)
		for i in 4:
			var r=opt.best[i]
			print(i," ",r)
			if r.cost>opt.baseline[i].cost: errors+=1
			if setup[4] and r.v[0]!=90: errors+=1
			if r.cost==INF:
				if setup[0]==8: errors+=1
				continue
			if setup[0]==25 and i!=1: errors+=1
			if setup[0]==25 and setup[2]==10: errors+=1
			if r.hands>setup[2] or (not setup[3] and r.hands>0): errors+=1
			var check=opt.evaluate(i,r.v,INF)
			if abs(check.cost-r.cost)>1e-6 or check.passed!=r.passed: errors+=1
	print("Failures: ",errors)
	quit(1 if errors else 0)
