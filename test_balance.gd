extends SceneTree
const P=preload("res://pose.gd")
const B=preload("res://balance.gd")
func vec(v):
	return [v.x,v.y,v.z]
func _init():
	var file=FileAccess.open("res://../build/cases.jsonl",FileAccess.WRITE)
	var errors=0
	for mode in [2,3]:
		var p=P.new(mode,0,0,P.PRESETS[mode][0],P.PRESETS[mode][1])
		var s=1 if mode==2 else -1
		p.com=Vector3(0.205 if mode==2 else -0.095,0.65,0)+Vector3.RIGHT*0.08*s
		p.foot_point=p.com-Vector3.UP*0.65
		p.margin=-0.08
		var result=B.solve(p,mode,0.7)
		var distance=abs(p.hands.x-p.com.x)+0.08
		if result.state!="ok" or abs(result.effort-B.WEIGHT*0.08/distance)>0.01: errors+=1
		if B.solve(p,mode,0.7,false).state!="edge": errors+=1
	for slope in [16,17]:
		var p=P.new(0,slope,0,48,32)
		if B.solve(p,0,0.30).state!=("ok" if slope==16 else "slip"): errors+=1
	var tree=P.new(1,0,0,46,12)
	for limb in tree.limbs: limb[4]=limb[6]-Vector3.RIGHT*0.5
	var tree_result=B.solve(tree,1,0.7)
	if tree_result.state!="ok" or abs(tree_result.effort+B.WEIGHT*tree.margin/tree.hands.y)>0.01: errors+=1
	print("Analytic failures: ",errors)
	var rng=RandomNumberGenerator.new()
	rng.seed=743
	for mode in 4:
		for i in 400:
			var slope=rng.randi_range(0,30)
			var yaw=rng.randi_range(0,359)
			var p=P.new(mode,slope,yaw,rng.randi_range(36,68),rng.randi_range(-5,55),rng.randi_range(-12,12))
			if p.issue!="": continue
			var mu=0.3 if i%2 else 0.7
			var result=B.solve(p,mode,mu)
			if result.state=="error": errors+=1
			if result.state=="ok":
				for f in result.feet:
					if f.slide(p.normal).length()>mu*f.dot(p.normal)+0.01:
						errors+=1
			var row=[mode,mu,vec(p.normal),vec(p.com),B.corners(p).map(vec),[vec(p.limbs[0][6]),vec(p.limbs[1][6])],[vec(B.direction(p,mode,0)),vec(B.direction(p,mode,1))],result.get("effort",-1),slope,yaw]
			file.store_line(JSON.stringify(row,"",false,true))
	print("Random failures: ",errors)
	for mode in 4:
		var stats={}
		var t=Time.get_ticks_msec()
		for slope in range(0,31,2):
			for yaw in range(0,360,15):
				var p=P.new(mode,slope,yaw,P.PRESETS[mode][0],P.PRESETS[mode][1])
				for mu in [0.7,0.3]:
					var result=B.solve(p,mode,mu)
					var state=result.state
					if state=="error": errors+=1
					if state=="ok" and result.effort>0.001: state="load"
					stats[state]=stats.get(state,0)+1
					var row=[mode,mu,vec(p.normal),vec(p.com),B.corners(p).map(vec),[vec(p.limbs[0][6]),vec(p.limbs[1][6])],[vec(B.direction(p,mode,0)),vec(B.direction(p,mode,1))],result.get("effort",-1),slope,yaw]
					file.store_line(JSON.stringify(row,"",false,true))
		print(mode," ",stats," ",Time.get_ticks_msec()-t," ms")
	file.close()
	quit(1 if errors else 0)
