extends RefCounted

const Pose=preload("res://pose.gd")
const Balance=preload("res://balance.gd")
const Params=preload("res://parameters.gd")
const TICKS=10

var mu:float
var enabled:bool
var limit:float
var palm_mu:float
var hook:float
var ankle:float
var rays:int

# The caller has already scaled the hand limit for the body profile.
func _init(friction,hands,cap,palm=Params.PALM_MU,hook_n=0.0,ankle_limit=Params.ANKLE_DEFAULT_DEG,friction_rays=Balance.FRICTION_RAYS):
	mu=friction
	enabled=hands
	limit=cap
	palm_mu=palm
	hook=hook_n
	ankle=ankle_limit
	rays=friction_rays

static func load_state(effort:float,cap:float) -> String:
	if not is_finite(effort) or not is_finite(cap) or cap<0: return "error"
	return "ok" if effort<=cap else "limit"

static func apply_limit(result,cap):
	result.state=load_state(result.effort,cap)
	result.holds=result.state=="ok"
	result.cause="" if result.holds else result.state

func evaluate(p,with_range=false) -> Dictionary:
	var r=Balance.solve(p,p.support_mode,mu,enabled,rays,palm_mu,hook,ankle)
	if r.state=="ok":
		apply_limit(r,limit)
	else:
		r.holds=false
		r.cause=r.get("cause",r.state)
	if with_range: r.range=continuous_range(p)
	return r

func at_slope(p,angle,check_only=false):
	var v=p.settings
	var q=Pose.new(p.support_mode,angle,v[0],v[1],v[2],v[3],p.body)
	if check_only and certifies_support(q): return {"state":"ok","holds":true}
	return evaluate(q)

func continuous_range(p) -> Dictionary:
	return scan(func(angle): return at_slope(p,angle,true))

static func scan(sample:Callable) -> Dictionary:
	for degree in range(Params.MAX_SLOPE_DEG+1):
		var r=sample.call(degree)
		if r.holds: continue
		if degree==0 or r.state=="error":
			return {"last_ok":null,"boundary":null,"failed_at":degree,"cause":r.cause}
		var tick=(degree-1)*TICKS+1
		while tick<degree*TICKS:
			var probe=sample.call(float(tick)/TICKS)
			if not probe.holds:
				r=probe
				break
			tick+=1
		var failed=float(tick)/TICKS
		var last=float(tick-1)/TICKS
		if r.state=="error":
			return {"last_ok":null,"boundary":null,"failed_at":failed,"cause":"error"}
		# The rounded boundary can fall on the first failing tenth.
		var middle=sample.call((last+failed)/2)
		if middle.state=="error":
			return {"last_ok":null,"boundary":null,"failed_at":(last+failed)/2,"cause":"error"}
		return {"last_ok":last,"boundary":failed if middle.holds else last,"failed_at":failed,"cause":r.cause}
	return {"last_ok":Params.MAX_SLOPE_DEG,"boundary":Params.MAX_SLOPE_DEG,"failed_at":null,"cause":""}

# A slope scan only needs a feasible witness below the cap, not the minimum effort.
func certifies_support(p):
	if not enabled or p.support_mode==0 or limit<=0 or not is_finite(limit): return false
	if not is_finite(mu) or not is_finite(palm_mu) or not is_finite(hook) or minf(mu,minf(palm_mu,hook))<0: return false
	var grip=Vector3.UP.slide(p.normal).length()<=mu*p.normal.y
	if p.margin>=0 and grip: return false
	if not p.rejection(ankle).is_empty(): return false
	var cap=limit/(p.kg*9.81)
	if p.support_mode>=2:
		if grip:
			var hand=p.hands-Vector3.UP*p.normal.dot(p.hands)/p.normal.y
			var t=minf(cap,0.5)
			var q=p.sole.inverse()*((p.foot_point-hand*t)/(1.0-t))
			if q.x> -0.095 and q.x<0.205 and absf(q.z)<0.265: return true
		return rock_witness(p,cap)
	var a=Balance.direction(p,1,0)*0.5
	var b=Balance.direction(p,1,1)*0.5
	var torque=p.com.cross(Vector3.UP)
	var twist=p.limbs[0][6].cross(a)+p.limbs[1][6].cross(b)
	var bounds=Balance.tree_interval(p,a+b,twist)
	var lo=bounds[0]
	var hi=minf(bounds[1],cap)
	if lo>=hi: return false
	var dirs=Balance.ray_set(p,mu,rays)
	var points=Balance.corners(p)
	for t in [lo,lerpf(lo,hi,0.2)]:
		var ground=Vector3.UP-(a+b)*t
		if Balance.shared_load(p,1,t,ground,torque-twist*t,dirs,points)!=null: return true
	return false

func rock_witness(p,cap):
	var uphill=Vector3(-p.normal.x,0,-p.normal.z)
	var grade=uphill.length()/p.normal.y
	var shear=maxf(0,(grade-mu)/(1.0+mu*grade))
	var dirs=Balance.ray_set(p,mu,rays)
	var points=Balance.corners(p)
	# For ground direction UP - d, a vertical fraction y at the hands
	# requires horizontal force d*(1-y). Intersect that line with the force cap.
	var directions=[Vector3.ZERO] if grade<=mu else []
	if absf(uphill.x)>absf(uphill.z) or grade<=mu:
		var axis=(p.hands-p.com).slide(Vector3.UP).normalized()
		var low=-INF
		var high=INF
		for i in dirs.size():
			var wall=dirs[i].cross(dirs[(i+1)%dirs.size()])
			var rate=wall.dot(axis)
			if rate>0: high=minf(high,wall.y/rate)
			elif rate<0: low=maxf(low,wall.y/rate)
		if high-low>0.00002:
			if grade>mu: directions.append(axis*clampf(0,low+0.00001,high-0.00001))
			directions.append(axis*(low+0.00001))
	for extra in [0.01,0.04,0.10]:
		directions.append(uphill.normalized()*(shear+extra))
	for d in directions:
		var k=d.length_squared()
		var disc=cap*cap*(1.0+k)-k
		if disc<0: continue
		var vertical=minf((k+sqrt(disc))/(1.0+k)-0.000001,0.65)
		var magnitude=sqrt(k)
		var lower=maxf(0,(k-sqrt(disc))/(1.0+k))
		if magnitude+palm_mu>0: lower=maxf(lower,(magnitude-hook/(p.kg*9.81))/(magnitude+palm_mu))
		if lower>=vertical: continue
		# With fixed shear direction the pressure centre is (a-y*b)/(1-y).
		# Clip the hand's vertical fraction y to keep it inside both sole axes.
		var dir=Vector3.UP-d
		var den=dir.dot(p.normal)
		if den<=0: continue
		var basis=p.sole.inverse()
		var a=basis*(p.normal.cross(p.com.cross(Vector3.UP)-p.hands.cross(d))/den)
		var b=basis*(p.normal.cross(p.hands.cross(dir))/den)
		for edge in [[0.205-b.x,0.205-a.x],[b.x+0.095,a.x+0.095],[0.265-b.z,0.265-a.z],[b.z+0.265,a.z+0.265]]:
			if edge[0]>0: vertical=minf(vertical,edge[1]/edge[0])
			elif edge[0]<0: lower=maxf(lower,edge[1]/edge[0])
		if lower>=vertical: continue
		vertical=lerpf(lower,vertical,0.55)

		if d.length()*(1.0-vertical)>palm_mu*vertical+hook/(p.kg*9.81): continue
		var h=Vector3.UP*vertical+d*(1.0-vertical)
		if h.length()>cap: continue
		var ground=Vector3.UP-h
		var torque=p.com.cross(Vector3.UP)-p.hands.cross(h)
		var cp=p.sole.inverse()*(p.normal.cross(torque)/ground.dot(p.normal))
		if cp.x< -0.095 or cp.x>0.205 or absf(cp.z)>0.265: continue
		if Balance.shared_load(p,p.support_mode,h.length(),ground,torque,dirs,points,h)!=null: return true
	return false
