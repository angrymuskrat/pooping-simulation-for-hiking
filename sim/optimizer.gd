extends RefCounted

const Pose = preload("res://pose.gd")
const Balance = preload("res://balance.gd")
# Pose vector: heading (degrees), height (cm), lean (degrees), shift (cm).
const STEPS = [[15,4,6,3],[5,2,3,2],[1,1,1,1]]
const OFFSETS = [[0,-2,0,0],[0,2,0,0],[0,0,-3,0],[0,0,3,0],[0,0,0,-2],[0,0,0,2],[2,0,0,0]]
var slope:float
var mu:float
var cap:float
var enabled:bool
var fixed:bool
var best = []
var baseline = []
var checked = 0
var mode = 0
var queue = []
var seen = {}
var stage = 0
var anchor=[]
var numeric_errors = 0

var body=0
func _init(angle,friction,limit,hands,lock_heading,current,start,profile=0):
	body=profile
	slope=angle
	mu=friction
	cap=limit*Pose.ARM[body]
	enabled=hands
	fixed=lock_heading
	for i in 4:
		var v=[int(start[0]),Pose.PRESETS[i][0],Pose.PRESETS[i][1],0]
		if current==i: v=start.map(func(x): return int(x))
		var base=evaluate(i,v,INF)
		baseline.append(base)
		best.append(base)
	begin_mode()

func begin_mode():
	stage=0
	anchor=[]
	seen.clear()
	queue.clear()
	var original=baseline[mode].v
	seen[str(original)]=true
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

func refine():
	var center=best[mode].v
	anchor=center
	var step=STEPS[stage]
	stage+=1
	for axis in range(1 if fixed else 0,4):
		for sign_value in [-1,1]:
			var v=center.duplicate()
			v[axis]+=step[axis]*sign_value
			if axis==0: v[0]=posmod(int(v[0]),360)
			if v[1]>=36 and v[1]<=68 and v[2]>=-5 and v[2]<=55 and abs(v[3])<=12:
				queue.append(v)

func tick(budget_usec=6500):
	var end=Time.get_ticks_usec()+budget_usec
	while mode<4 and Time.get_ticks_usec()<end:
		if queue.is_empty():
			# Repeat a step size until the centre stops moving.
			if stage>0 and anchor!=best[mode].v: stage-=1
			if stage<STEPS.size() and best[mode].cost<INF:
				refine()
			else:
				mode+=1
				if mode<4: begin_mode()
			continue
		var v=queue.pop_back()
		var id=str(v)
		if seen.has(id): continue
		seen[id]=true
		var candidate=evaluate(mode,v,best[mode].cost)
		if candidate.cost<best[mode].cost:
			best[mode]=candidate
	return mode==4

static func exclusion(p,i):
	if p.issue!="": return p.issue
	# Keep the search in a squat and reject obvious body/prop intersections.
	for side in 2:
		var knee=p.knee_angle(side)
		if knee<70 or knee>155: return "Сгибание вне 70–155°"
		var leg=p.limbs[side]
		if i==2 and leg[1].x+0.075>p.hands.x-0.099: return "Колено пересекает валун"
		if i==1 and Vector2(leg[1].x-p.hands.x-0.046,leg[1].z).length()<0.168: return "Колено пересекает ствол"
		if i==3 and leg[5].y<p.hands.y: return "Локоть ниже опоры"
	return ""

func trial(i,v,offset):
	var p=Pose.new(i,slope+offset[0],v[0],v[1]+offset[1],v[2]+offset[2],v[3]+offset[3],body)
	if exclusion(p,i)!="": return {}
	var r=Balance.solve(p,i,mu,enabled)
	if r.state=="error": numeric_errors+=1
	if r.state!="ok" or r.effort>cap: return {}
	return r

func evaluate(i,v,bound):
	checked+=1
	var entry={"v":v,"cost":INF}
	var r=trial(i,v,[0,0,0,0])
	if r.is_empty(): return entry
	var knee=maxf(r.knees[0],r.knees[1])
	var elbow=maxf(r.elbows[0],r.elbows[1])
	var hip=maxf(r.hips[0],r.hips[1])
	var cost=Pose.joint_cost(body,knee,hip,elbow)+0.20*r.effort/cap
	var passed=0
	for offset in OFFSETS:
		# Remaining penalties cannot improve this candidate.
		if cost>=bound: return entry
		if trial(i,v,offset).is_empty(): cost+=0.50/OFFSETS.size()
		else: passed+=1
	return {"v":v,"cost":cost,"knee":knee,"elbow":elbow,"hip":hip,"hands":r.effort,"passed":passed}
