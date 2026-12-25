extends SceneTree

const Pose=preload("res://pose.gd")
const Balance=preload("res://balance.gd")
const FILE="res://../golden/solver.jsonl"
const TOLERANCE=0.001

func sample_case(rng,mode):
	var slope=rng.randi_range(0,30)
	var yaw=rng.randi_range(0,359)
	var height=rng.randi_range(36,68)
	var lean=rng.randi_range(-5,55)
	var shift=rng.randi_range(-12,12)
	var body=rng.randi_range(0,2)
	var mu=[0.30,0.70][rng.randi_range(0,1)]
	var hands=bool(rng.randi_range(0,1))
	var pose=Pose.new(mode,slope,yaw,height,lean,shift,body)
	var r=Balance.solve_statics(pose,mode,mu,hands,8,0.0,0.0)
	return {"inputs":[mode,slope,yaw,height,lean,shift,body,mu,hands],"state":r.state,
		"effort":r.get("effort"),"knees":r.get("knees"),"hips":r.get("hips"),"elbows":r.get("elbows")}

func matches(actual,expected):
	if actual is Array:
		if not expected is Array or actual.size()!=expected.size(): return false
		for i in actual.size():
			if not matches(actual[i],expected[i]): return false
		return true
	if actual is float or actual is int:
		return expected is float and abs(actual-expected)<=TOLERANCE
	return actual==expected

func _init():
	var update="--update" in OS.get_cmdline_user_args()
	var file=FileAccess.open(FILE,FileAccess.WRITE if update else FileAccess.READ)
	if not file:
		printerr(FILE," unavailable: ",FileAccess.get_open_error())
		quit(1)
		return
	var rng=RandomNumberGenerator.new()
	rng.seed=2512
	var errors=0
	for i in 1200:
		var row=sample_case(rng,i/300)
		if update:
			file.store_line(JSON.stringify(row,"",true,true))
			continue
		var expected=JSON.parse_string(file.get_line())
		for key in row:
			if not expected is Dictionary or not expected.has(key) or not matches(row[key],expected[key]):
				if errors<5: printerr("Case ",i," ",key,": ",row," expected ",expected)
				errors+=1
				break
	if update:
		file.flush()
		if file.get_error()!=OK: errors+=1
	elif file.get_position()!=file.get_length(): errors+=1
	file.close()
	print("1200 cases. Failures: ",errors)
	quit(1 if errors else 0)
