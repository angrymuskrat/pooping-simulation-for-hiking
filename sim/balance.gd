extends RefCounted

# Forces are normalized by weight. A column is (force, moment at ankle midpoint).
const WEIGHT = 75.0 * 9.81
const FRICTION_RAYS=32
const PIVOT_LIMIT=180
const EPS = 1e-6
const RETRY_EPS = 1e-10
const UP = Vector3.UP
const Params=preload("res://parameters.gd")
const Pose = preload("res://pose.gd")

static func direction(p, mode:int, i:int) -> Vector3:
	if mode == 1:
		return (p.limbs[i][6]-p.limbs[i][4]).normalized()
	return UP

# The four extreme corners span all eight coplanar contact columns.
static func corners(p) -> Array:
	var result = []
	for z in [-0.265,0.265]:
		for x in [-0.095,0.205]:
			result.append(p.sole*Vector3(x,0,z))
	return result

static func ray_set(p,mu:float,rays:int) -> Array:
	var a = UP.slide(p.normal)
	if a.length()<0.00001:
		a = Vector3.RIGHT
	else:
		a = a.normalized()
	var b = p.normal.cross(a)
	var directions = []
	for k in rays:
		var theta = TAU*k/rays
		directions.append(p.normal+mu*(cos(theta)*a+sin(theta)*b))
	return directions

static func outputs(p,mode,t,feet,points,rock=null):
	var weight=p.kg*9.81
	var hand = direction(p,mode,0)*t*0.5
	var hand2 = direction(p,mode,1)*t*0.5
	if rock!=null:
		hand=rock*0.5
		hand2=hand
	var total = hand+hand2-UP
	var moment = p.com.cross(-UP)+p.limbs[0][6].cross(hand)+p.limbs[1][6].cross(hand2)
	var loads = [Vector3.ZERO,Vector3.ZERO]
	var positions = [Vector3.ZERO,Vector3.ZERO]
	var knees = [Vector3.ZERO,Vector3.ZERO]
	var hips = [0.0,0.0]
	var elbows = [0.0,0.0]
	for j in 4:
		var side = j >> 1
		loads[side] += feet[j]*weight
		knees[side] += (points[j]-p.limbs[side][1]).cross(feet[j])
		positions[side] += points[j]*feet[j].dot(p.normal)
		total += feet[j]
		moment += points[j].cross(feet[j])
	for i in 2:
		# Distal free bodies. Keep the same mass centres as pose.gd.
		var limb = p.limbs[i]
		knees[i] += (limb[2]-limb[1]).cross(-UP)*(0.046*0.43)
		knees[i] += (limb[3]+p.sole.x*0.052-limb[1]).cross(-UP)*0.014
		var thigh = limb[1]-limb[0]
		var distal = loads[i]/weight-UP*(0.046+0.014)
		hips[i] = (knees[i]+thigh.cross(distal-UP*(0.1*0.43))).length()*weight
		knees[i] = knees[i].length()*weight
		var wrist_force = hand if i==0 else hand2
		elbows[i] = (limb[6]-limb[5]).cross(wrist_force-UP*0.022*0.56).length()*weight
		var normal_load = loads[i].dot(p.normal)
		positions[i] = positions[i]*weight/normal_load if normal_load>0.001 else p.limbs[i][3]
	if not total.is_finite() or not moment.is_finite() or maxf(total.length(),moment.length())>0.00002:
		return {"state":"error"}
	var ground = loads[0]+loads[1]
	return {"state":"ok","effort":t*weight,"feet":loads,"positions":positions,"knees":knees,"elbows":elbows,"hips":hips,
		"normal":ground.dot(p.normal),"shear":ground.slide(p.normal).length(),
		"hands":[hand*weight,hand2*weight],"residual":maxf(total.length(),moment.length())*weight}

static func solve(p,mode:int,mu:float,enabled:bool=true,rays:int=FRICTION_RAYS,palm_mu:float=Params.PALM_MU,hook:float=0.0,ankle_limit:float=Params.ANKLE_DEFAULT_DEG) -> Dictionary:
	var rejection=p.rejection(ankle_limit)
	if not rejection.is_empty(): return rejection
	return solve_statics(p,mode,mu,enabled,rays,palm_mu,hook)

static func solve_statics(p,mode:int,mu:float,enabled:bool=true,rays:int=FRICTION_RAYS,palm_mu:float=Params.PALM_MU,hook:float=0.0) -> Dictionary:
	if not is_finite(mu) or not is_finite(palm_mu) or not is_finite(hook) or minf(mu,minf(palm_mu,hook))<0:
		return {"state":"error"}
	var r=solve_ordered(p,mode,mu,enabled,rays,0,palm_mu,hook)
	# Degenerate contact bases can stall the pivot rule. Reorder the same
	# cone generators and verify the residual again before giving up.
	if mode>0 and r.state=="error":
		r=solve_ordered(p,mode,mu,enabled,rays,rays/2,palm_mu,hook)
	return r

static func has_grip(p,mu):
	return UP.slide(p.normal).length()<=mu*p.normal.y+1e-7

static func solve_ordered(p,mode,mu,enabled,rays,rotation,palm_mu,hook):
	if p.issue!="": return {"state":"invalid"}
	var points = corners(p)
	# Gravity is along the uphill friction ray. Vertical corner reactions
	# suffice exactly when the plumb line hits the hull and tan(slope)<=mu.
	var grip=has_grip(p,mu)
	if grip and p.margin>=-1e-7:
		var local = p.sole.inverse()*p.foot_point
		var x = clampf((local.x+0.095)/0.30,0,1)
		var z = clampf((local.z+0.265)/0.53,0,1)
		return outputs(p,mode,0.0,[UP*(1-x)*(1-z),UP*x*(1-z),UP*(1-x)*z,UP*x*z],points)
	if mode==0 or not enabled:
		return {"state":"edge" if grip else ("slip" if p.margin>=0 else "both")}
	if mode>=2:
		if palm_mu>0 or hook>0:
			var rock_dirs=ray_set(p,mu,rays)
			for i in rotation: rock_dirs.append(rock_dirs.pop_front())
			return rock_contact(p,mode,points,rock_dirs,palm_mu,hook/(p.kg*9.81),rotation!=0)
		# Without friction or hook, subtracting t
		# times the palm projection leaves a scaled foot rectangle (1-t).
		var c = p.sole.inverse()*p.foot_point
		var h = p.sole.inverse()*(p.hands-UP*p.normal.dot(p.hands)/p.normal.y)
		var low = 0.0
		var high = 1.0
		for row in [[c.x,h.x,0.205],[-c.x,-h.x,0.095],[c.z,h.z,0.265],[-c.z,-h.z,0.265]]:
			var d = row[1]-row[2]
			var v = row[0]-row[2]
			if d>EPS: low=maxf(low,v/d)
			elif d< -EPS: high=minf(high,v/d)
			elif v>EPS: return {"state":"edge"}
		if low>high+1e-7 or low>=1.0: return {"state":"edge" if grip else "both"}
		if not grip: return {"state":"slip"}
		var q = (c-low*h)/(1.0-low)
		var x = clampf((q.x+0.095)/0.30,0,1)
		var z = clampf((q.z+0.265)/0.53,0,1)
		var f = UP*(1.0-low)
		return outputs(p,mode,low,[f*(1-x)*(1-z),f*x*(1-z),f*(1-x)*z,f*x*z],points)
	var dirs = ray_set(p,mu,rays)
	for i in rotation: dirs.append(dirs.pop_front())
	var solution = tree_lp(p,points,dirs,RETRY_EPS if rotation else EPS)
	if solution.is_empty(): return {"state":"error"}
	if solution[0]<0:
		# With unconstrained tangential forces only the centre of pressure
		# constraints remain. Test their four linear inequalities.
		var u = (direction(p,1,0)+direction(p,1,1))*0.5
		var m = (p.limbs[0][6].cross(direction(p,1,0))+p.limbs[1][6].cross(direction(p,1,1)))*0.5
		var bounds=tree_interval(p,u,m)
		return {"state":"slip" if bounds[0]<=bounds[1] and p.normal.y-bounds[0]*p.normal.dot(u)>EPS else "edge"}
	var t = solution[0]
	var ground = UP-(direction(p,1,0)+direction(p,1,1))*t*0.5
	var torque = p.com.cross(UP)
	for i in 2:
		torque-=p.limbs[i][6].cross(direction(p,1,i))*t*0.5
	var split=shared_load(p,mode,t,ground,torque,dirs,points)
	if split!=null: return split
	var forces = []
	for i in 4:
		var f = Vector3.ZERO
		for k in rays:
			f+=dirs[k]*solution[1+i*rays+k]
		forces.append(f)
	return outputs(p,mode,solution[0],forces,points)

static func tree_interval(p,u,m):
	var lo = 0.0
	var hi = INF
	for axis in [p.sole.x,-p.sole.x,p.sole.z,-p.sole.z]:
		var edge = 0.265 if absf(axis.dot(p.sole.z))>0.5 else (0.205 if axis.dot(p.sole.x)>0 else 0.095)
		var a = p.normal.cross(p.com.cross(UP)).dot(axis)-edge*p.normal.y
		var b = p.normal.cross(m).dot(axis)-edge*p.normal.dot(u)
		if absf(b)<EPS and a>EPS: return [INF,-INF]
		if b>EPS: lo=maxf(lo,a/b)
		if b< -EPS: hi=minf(hi,a/b)
	return [lo,hi]

# A simplex vertex can create arbitrary opposing shear at the feet.
# Prefer proportional sharing with a twist correction inside both friction polygons.
static func shared_load(p,mode,t,ground,torque,dirs,points,rock=null):
	var rays=dirs.size()
	if ground.dot(p.normal)>EPS:
		var cp = p.normal.cross(torque)/ground.dot(p.normal)
		var z = clampf((cp.dot(p.sole.z)+0.265)/0.53,0,1)
		var x = clampf((cp.dot(p.sole.x)+0.095)/0.30,0,1)
		var twist = (torque-cp.cross(ground)).dot(p.normal)/0.53
		var right = ground*z+p.sole.x*twist
		var left = ground-right
		var inside = true
		for i in rays:
			var wall = dirs[i].cross(dirs[(i+1)%rays])
			if minf(wall.dot(left),wall.dot(right))< -1e-7:
				inside=false
				break
		if inside:
			var split=outputs(p,mode,t,[left*(1-x),left*x,right*(1-x),right*x],points,rock)
			if split.state=="ok": return split
	return null

# Two lexicographic objectives: first remove artificial variables, then
# minimize total hand tension without sacrificing feasibility.
static func tree_lp(p,points,dirs,pivot_eps) -> PackedFloat64Array:
	var cols = []
	var u = direction(p,1,0)*0.5
	var v = direction(p,1,1)*0.5
	cols.append([u+v,p.limbs[0][6].cross(u)+p.limbs[1][6].cross(v)])
	for point in points:
		for d in dirs: cols.append([d,point.cross(d)])
	return simplex(cols,[UP,p.com.cross(UP)],dirs.size(),null,pivot_eps)

static func simplex(cols:Array,rhs:Array,rays:int,cut=null,pivot_eps:float=EPS) -> PackedFloat64Array:
	var n:int = cols.size()
	var rows:Array[PackedFloat64Array] = []
	var basic:Array[int] = []
	for i:int in 8:
		var row:PackedFloat64Array = PackedFloat64Array()
		row.resize(n+7)
		rows.append(row)
	var phase_row:PackedFloat64Array=rows[6]
	for i:int in 6:
		var val:float = rhs[i/3][i%3]
		var sign_b:float = -1.0 if val<0 else 1.0
		var row:PackedFloat64Array = rows[i]
		for j:int in n:
			var column:Vector3=cols[j][i/3]
			row[j]=sign_b*column[i%3]
			phase_row[j]-=row[j]
		row[n+i]=1
		row[-1]=absf(val)
		rows[6][-1]-=row[-1]
		basic.append(n+i)
	if cut==null: rows[7][0]=1.0
	var objective:PackedFloat64Array=rows[7]
	for iteration:int in PIVOT_LIMIT:
		var enter:int = -1
		for j:int in n+6:
			var phase:float=phase_row[j]
			if phase< -pivot_eps or (absf(phase)<=pivot_eps and objective[j]< -pivot_eps):
				if j in basic: continue
				if rays<=8 or iteration>=PIVOT_LIMIT/2:
					enter=j
					break
				# Adjacent rays can consume the pivot budget in angular order.
				if enter<0 or phase<phase_row[enter]-pivot_eps or (absf(phase-phase_row[enter])<=pivot_eps and objective[j]<objective[enter]):
					enter=j
		if enter<0:
			if rows[6][-1]< -(1e-7 if cut==null else 0.000003):
				if cut!=null:
					# Phase I dual separates this requested wrench from the foot cone.
					for i:int in 6:
						cut[i/3][i%3]=(1.0-rows[6][n+i])*(1.0 if rhs[i/3][i%3]>=0 else -1.0)
				return PackedFloat64Array([-1.0])
			var result = PackedFloat64Array()
			result.resize(n)
			for i:int in 6:
				if basic[i]<n: result[basic[i]]=maxf(0.0,rows[i][-1])
			return result
		var leave:int = -1
		var ratio:float = INF
		for i:int in 6:
			if rows[i][enter]<=pivot_eps: continue
			var r:float = maxf(rows[i][-1],0)/rows[i][enter]
			if r<ratio-1e-11 or (absf(r-ratio)<=1e-11 and basic[i]<basic[leave]):
				leave=i
				ratio=r
		if leave<0: return PackedFloat64Array()
		var pivot:PackedFloat64Array = rows[leave]
		var denom:float = pivot[enter]
		for j:int in n+7: pivot[j]/=denom
		for i:int in 8:
			if i==leave: continue
			var row:PackedFloat64Array = rows[i]
			var factor:float = row[enter]
			if factor==0: continue
			for j:int in n+7: row[j]-=factor*pivot[j]
		basic[leave]=enter
	return PackedFloat64Array()

# Project zero onto half-spaces n dot h >= d. Each violated plane
# reduces the search to that plane, then to a clipped line.
static func closest(planes,start,h,plane_tol):
	for i in range(start,planes.size()):
		var a=planes[i][0]
		var d=planes[i][1]
		# A fresh separating plane must move the rejected force even for a tiny gap.
		if a.dot(h)>=d-(1e-7 if start==0 else 0.0): continue
		h=a*d
		for j in i:
			var b=planes[j][0]
			var e=planes[j][1]
			if b.dot(h)>=e-plane_tol: continue
			# Nearly parallel palm tangents lose the sign of a clipping
			# constraint if their intersection uses single-precision Vector3.
			var dx=a.y*b.z-a.z*b.y
			var dy=a.z*b.x-a.x*b.z
			var dz=a.x*b.y-a.y*b.x
			var sq=dx*dx+dy*dy+dz*dz
			if sq<1e-16: return null
			var x=((b.y*dz-b.z*dy)*d+(dy*a.z-dz*a.y)*e)/sq
			var y=((b.z*dx-b.x*dz)*d+(dz*a.x-dx*a.z)*e)/sq
			var z=((b.x*dy-b.y*dx)*d+(dx*a.y-dy*a.x)*e)/sq
			var length=sqrt(sq)
			dx/=length
			dy/=length
			dz/=length
			var low=-INF
			var high=INF
			for k in j:
				var n=planes[k][0]
				var delta=planes[k][1]-(n.x*x+n.y*y+n.z*z)
				var rate=n.x*dx+n.y*dy+n.z*dz
				if rate>1e-7: low=maxf(low,delta/rate)
				elif rate< -1e-7: high=minf(high,delta/rate)
				elif delta>2e-7: return null
			if low>high+2e-7: return null
			var t=clampf(0,low,high)
			h=Vector3(x+dx*t,y+dy*t,z+dz*t)
	return h

static func rock_contact(p,mode,points,dirs,palm_mu,hook,retry):
	var torque=p.com.cross(UP)
	var planes=[[UP,0.0]]
	for i in dirs.size():
		var wall=dirs[i].cross(dirs[(i+1)%dirs.size()]).normalized()
		planes.append([-wall,-wall.y])
	# Bounds on the centre of pressure, multiplied by the normal load.
	for axis in [p.sole.x,-p.sole.x,p.sole.z,-p.sole.z]:
		var edge=maxf(points[0].dot(axis),points[3].dot(axis))
		var v=axis.cross(p.normal)
		var n=v.cross(p.hands)-edge*p.normal
		planes.append([n.normalized(),(v.dot(torque)-edge*p.normal.y)/n.length()])
	var cols=[]
	var start=0
	var h=Vector3.ZERO
	for iteration in 60:
		# On retry, keep small cuts that would otherwise alternate between two rejected forces.
		h=closest(planes,start,h,RETRY_EPS if retry else 1e-7)
		if h==null: return {"state":"edge" if p.margin<0 else "slip"}
		start=planes.size()
		var lateral=Vector3(h.x,0,h.z)
		if lateral.length()>palm_mu*h.y+hook+3e-7:
			var n=UP*palm_mu-lateral.normalized()
			planes.append([n.normalized(),-hook/n.length()])
			continue
		var remaining=torque-p.hands.cross(h)
		var split=shared_load(p,mode,h.length(),UP-h,remaining,dirs,points,h)
		if split!=null: return split
		if cols.is_empty():
			for point in points:
				for d in dirs: cols.append([d,point.cross(d)])
		var dual=[Vector3.ZERO,Vector3.ZERO]
		var weights=simplex(cols,[UP-h,remaining],dirs.size(),dual,RETRY_EPS if retry else EPS)
		if weights.is_empty():
			return {"state":"error"}
		if weights[0]<0:
			var n=dual[0]+dual[1].cross(p.hands)
			if n.length_squared()<1e-14: return {"state":"edge"}
			planes.append([n.normalized(),(dual[0].y+dual[1].dot(torque))/n.length()])
			continue
		var feet=[]
		for i in 4:
			var f=Vector3.ZERO
			for k in dirs.size(): f+=dirs[k]*weights[i*dirs.size()+k]
			feet.append(f)
		return outputs(p,mode,h.length(),feet,points,h)
	return {"state":"error"}
