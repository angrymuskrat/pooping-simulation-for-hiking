extends SceneTree
const P=preload("res://pose.gd")
const B=preload("res://balance.gd")
const LEVELS=[8,16,32,64]

func vec(v):
	return [v.x,v.y,v.z]

func record(file,p,mu,result,slope,yaw,hook=0.0):
	var mode=p.support_mode
	var row=[mode,mu,vec(p.normal),vec(p.com),B.corners(p).map(vec),[vec(p.limbs[0][6]),vec(p.limbs[1][6])],
		[vec(B.direction(p,mode,0)),vec(B.direction(p,mode,1))],result.get("effort",-1),slope,yaw,0.5,hook,B.FRICTION_RAYS,p.kg]
	file.store_line(JSON.stringify(row,"",false,true))

func check_front_contact(file):
	# Frozen perturbation of [180,62,55,-10] at the onset of sliding.
	var yaw=185.58217763900757
	var mu=0.304821775294839
	var p=P.new(2,17,yaw,62.91462010145187,54.46231031417847,-11.82653188705444)
	var result=B.solve(p,2,mu)
	record(file,p,mu,result,17,yaw)
	if result.state!="ok" or result.effort<=0 or result.residual>0.001:
		printerr("front contact at friction boundary ",result)
		return 1
	return 0

func _init():
	if "--cone" in OS.get_cmdline_user_args():
		quit(cone_test())
		return
	var file=FileAccess.open("res://../build/cases.jsonl",FileAccess.WRITE)
	var errors=check_front_contact(file)
	var batch=preload("res://reliability.gd").new(0)
	for i in [28,44,68]:
		var d=batch.offsets[i]
		var p=P.new(3,2,180+d[0],40+d[1],10+d[2],8+d[3],2)
		var mu=B.Params.MUD.mu*d[4]
		var result=B.solve(p,3,mu)
		record(file,p,mu,result,2,p.settings[0])
		if result.state!="ok" or result.effort<=0 or result.residual>0.001:
			printerr("rear contact on mud ",i," ",result)
			errors+=1
	for height in [38,46,54,62]:
		for lean in [0,15,30]:
			if height==38 and lean==30: continue
			var p=P.new(1,16.7,90,height,lean,0 if lean==30 else 10)
			var result=B.solve(p,1,0.3)
			record(file,p,0.3,result,16.7,90)
			if result.state!="slip":
				printerr("tree across wet slope ",height," ",lean," ",result.state)
				errors+=1
	for mode in [2,3]:
		var p=P.new(mode,0,0,P.PRESETS[mode][0],P.PRESETS[mode][1])
		var s=1 if mode==2 else -1
		p.com=Vector3(0.205 if mode==2 else -0.095,0.65,0)+Vector3.RIGHT*0.08*s
		p.foot_point=p.com-Vector3.UP*0.65
		p.margin=-0.08
		var result=B.solve_statics(p,mode,0.7,true,B.FRICTION_RAYS,0.0,0.0)
		var distance=abs(p.hands.x-p.com.x)+0.08
		if result.state!="ok" or abs(result.effort-B.WEIGHT*0.08/distance)>0.01: errors+=1
		if B.solve_statics(p,mode,0.7,false).state!="edge": errors+=1
	for slope in [16,17]:
		var p=P.new(0,slope,0,48,32)
		if B.solve_statics(p,0,0.30).state!=("ok" if slope==16 else "slip"): errors+=1
	var rock=P.new(2,24,0,60,46)
	var front=B.solve_statics(rock,2,0.3)
	if front.state=="ok" and abs(front.knees[0]-front.knees[1])>0.01:
		printerr("asymmetric knee moments on a symmetric slope")
		errors+=1
	if front.state!="ok":
		printerr("palm friction missing on wet slope")
		errors+=1
	var tree=P.new(1,0,0,46,12)
	for limb in tree.limbs: limb[4]=limb[6]-Vector3.RIGHT*0.5
	var tree_result=B.solve_statics(tree,1,0.7)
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
			var previous=INF
			for hook in ([0.0,175.0,350.0] if mode>=2 else [0.0]):
				var result=B.solve_statics(p,mode,mu,true,B.FRICTION_RAYS,0.5,hook)
				if result.state=="error" or result.get("effort",INF)>previous+0.002:
					printerr("monotonicity or solver ",[mode,slope,yaw,i,hook,result.state])
					errors+=1
				previous=result.get("effort",INF)
				if result.state=="ok":
					for f in result.feet:
						if f.slide(p.normal).length()>mu*f.dot(p.normal)+0.01:
							errors+=1
					if mode>=2:
						var h=result.hands[0]+result.hands[1]
						if h.y< -0.001 or h.slide(Vector3.UP).length()>0.5*h.y+hook+0.002 or abs(h.length()-result.effort)>0.002:
							errors+=1
				record(file,p,mu,result,slope,yaw,hook)
	print("Random failures: ",errors)
	for mode in 4:
		var preset=P.PRESETS[mode]
		for angle in range(30,46):
			for yaw in range(0,361,15):
				var p=P.new(mode,angle,yaw,preset[0],preset[1])
				for weather in B.Params.WEATHER:
					var r=B.solve(p,mode,weather.mu)
					if r.state=="error" or (r.state=="ok" and not is_finite(r.effort)):
						printerr("steep slope ",[mode,angle,yaw,weather.mu])
						errors+=1
	for mode in 4:
		var stats={}
		var t=Time.get_ticks_msec()
		for slope in range(0,31,2):
			for yaw in range(0,360,15):
				var p=P.new(mode,slope,yaw,P.PRESETS[mode][0],P.PRESETS[mode][1])
				for mu in [0.7,0.3]:
					var result=B.solve_statics(p,mode,mu)
					var state=result.state
					if mu==0.3 and [mode,slope,yaw] in [[2,22,315],[2,24,45],[2,30,15],[3,30,30]] and state!="ok":
						printerr("palm tangent clipping ",[mode,slope,yaw])
						errors+=1
					if state=="error":
						printerr("grid ",[mode,slope,yaw,mu])
						errors+=1
					if state=="ok" and result.effort>0.001: state="load"
					stats[state]=stats.get(state,0)+1
					record(file,p,mu,result,slope,yaw)
		print(mode," ",stats," ",Time.get_ticks_msec()-t," ms")
	file.close()
	quit(1 if errors else 0)

func cone_test():
	var rng=RandomNumberGenerator.new()
	rng.seed=2508
	var samples=[]
	var inputs=[]
	while samples.size()<500:
		var mode=samples.size()%4
		var pose_args=[mode,rng.randi_range(0,30),rng.randi_range(0,359),rng.randi_range(36,68),
			rng.randi_range(-5,55),rng.randi_range(-12,12),rng.randi_range(0,2)]
		var p=P.new.callv(pose_args)
		if p.exclusion()!="": continue
		var weather=B.Params.WEATHER[rng.randi_range(0,2)]
		var hook=B.Params.HOOK_FRACTIONS[rng.randi_range(0,2)]*B.Params.HOOK_MAX_N
		samples.append([p,mode,weather.mu,true,0,weather.palm,hook])
		inputs.append(pose_args+[weather.mu,hook])
	var results={}
	var elapsed={}
	for rays in LEVELS:
		var rows=[]
		var start=Time.get_ticks_usec()
		for args in samples:
			args[4]=rays
			rows.append(B.solve.callv(args))
		elapsed[rays]=(Time.get_ticks_usec()-start)/1000.0
		results[rays]=rows
	var failed=B.FRICTION_RAYS not in LEVELS
	for rays in LEVELS:
		var errors=0
		var changed=0
		var zero=0
		var unavailable=0
		var count=0
		var total=0.0
		var worst=0.0
		var index=-1
		for i in samples.size():
			var r=results[rays][i]
			var ref=results[64][i]
			if r.state in ["invalid","error"] or ref.state in ["invalid","error"]:
				if errors<5: print("solver failure ",rays," ",i," ",inputs[i])
				errors+=1
				continue
			if (r.state=="ok")!=(ref.state=="ok"):
				changed+=1
				continue
			if ref.state!="ok":
				unavailable+=1
				continue
			if ref.effort==0:
				zero+=1
				if r.effort!=0: changed+=1
				continue
			var diff=absf(r.effort-ref.effort)/ref.effort
			count+=1
			total+=diff
			if diff>worst:
				worst=diff
				index=i
		var control=B.solve(P.new(1,18,45,46,12),1,0.3,true,rays)
		print("%d rays %.2f ms, errors %d, changed %d, zero %d, loads %d, mean %.5f%%, max %.5f%% at %d, control %s"%
			[rays,elapsed[rays],errors,changed,zero,count,100*total/maxi(1,count),100*worst,index,control.get("effort",control.state)])
		print("both infeasible ",unavailable)
		if index>=0: print("worst inputs ",inputs[index]," N ",results[rays][index].effort," vs ",results[64][index].effort)
		if rays==B.FRICTION_RAYS and (errors or changed or worst>0.05 or not count or not zero): failed=true
	return 1 if failed else 0
