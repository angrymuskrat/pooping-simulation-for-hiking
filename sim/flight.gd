extends RefCounted

# SI units. Adjustable demonstration presets, not population measurements.
const PROFILES=["Мужской","Женский"]
const OFFSET=[14,6]
const ANGLE=[50,18]
const G=9.81
const R=0.034
const MODES=["Оба профиля","Мужской","Женский","Без струи"]
const N=9
var inverse:Basis
var normal:Vector3
var boots=[]
var prop
var hip:Vector3
var wet:bool

func _init(p,mode,moist):
	inverse=p.sole.inverse()
	normal=p.normal
	hip=p.hip
	wet=moist
	for leg in p.limbs:
		var foot=inverse*leg[3]
		boots.append(AABB(foot+Vector3(-0.095,0,-0.062),Vector3(0.30,0.12,0.124)))
	if mode==1: prop=AABB(Vector3(0.30,-0.57,-0.09),Vector3(0.19,5,0.18))
	if mode>=2:
		var center=Vector3(0.896,0.658,0) if mode==2 else Vector3(-0.926,0.538,0)
		prop=AABB(center-Vector3(0.27,1.42,0.4),Vector3(0.54,1.42,0.8))

# Sweep a segment in the shoe frame. The expanded boxes are conservative at corners.
func contact(a:Vector3,b:Vector3,r:float):
	var closest=INF
	var item=0
	var u=inverse*a
	var v=inverse*b
	for i in 2:
		var pt=boots[i].grow(r).intersects_segment(u,v)
		if pt!=null and u.distance_to(pt)<closest:
			item=i+1
			closest=u.distance_to(pt)
	if prop!=null:
		var obstacle=prop.grow(r).intersects_segment(a,b)
		if obstacle!=null and a.distance_to(obstacle)<closest:
			item=3
			closest=a.distance_to(obstacle)
	if not item: return null
	return [item,a.move_toward(b,closest)]

func trace(start:Vector3,velocity:Vector3,solid:bool):
	var r=R if solid else 0.004
	var h=maxf(0,normal.dot(start)-r)
	var vn=velocity.dot(normal)
	var gn=G*normal.y
	var impact=(vn+sqrt(vn*vn+2*gn*h))/gn
	var path=PackedVector3Array([start])
	var times=PackedFloat32Array([0])
	var hit=0
	var distance=0.0
	for k in range(1,21):
		var t=impact*k/20.0
		var point=start+velocity*t+Vector3.DOWN*(0.5*G*t*t)
		var collision=contact(path[-1],point,r)
		if collision:
			hit=collision[0]
			t=lerpf(times[-1],t,path[-1].distance_to(collision[1])/maxf(0.000001,path[-1].distance_to(point)))
			point=collision[1]
		path.append(point)
		times.append(t)
		if hit: break
	var air=times[-1]
	if solid and not hit:
		# Perfectly dissipative landing, then a solid sphere on the local tangent plane.
		var along=Vector3.DOWN.slide(normal)
		var resistance=0.12 if wet else 0.28
		var acc=(5.0/7)*G*maxf(0,along.length()-resistance*normal.y)
		if acc>0.0001:
			var land=path[-1]
			var end=land+along.normalized()*minf(0.6,0.5*acc)
			var stop=contact(land,end,r)
			if stop:
				hit=stop[0]
				end=stop[1]
			distance=land.distance_to(end)
			var duration=sqrt(2*distance/acc)
			for k in range(1,21):
				path.append(land.lerp(end,(k/20.0)**2))
				times.append(air+duration*k/20.0)
	return {"path":path,"times":times,"air":air,"hit":hit,"shoe":hit in [1,2],"distance":distance}

func loads():
	var paths=[]
	for x in [-0.32,0.0,0.32]:
		for z in [-0.36,0.0,0.36]:
			paths.append(trace(hip+Vector3(-0.055,-0.13,0),Vector3(x,0,z),true))
	return paths

func jets(offset,angle):
	var paths=[]
	var theta=deg_to_rad(angle)
	for speed in [1.0,1.6,2.2]:
		for z in [-0.75,0.0,0.75]:
			paths.append(trace(hip+Vector3(offset/100.0,-0.116,0),Vector3(speed*sin(theta),-speed*cos(theta),z),false))
	return paths

static func count_hits(traces):
	var hits=0
	for t in traces: hits+=int(t.shoe)
	return hits

static func count_rolls(traces):
	var rolls=0
	for t in traces: rolls+=int(t.distance>=0.25)
	return rolls

func summary():
	var load_paths=loads()
	return {"cargo":count_hits(load_paths),"roll":count_rolls(load_paths),
		"male":count_hits(jets(OFFSET[0],ANGLE[0])),"female":count_hits(jets(OFFSET[1],ANGLE[1]))}

static func at(t,seconds):
	for i in range(1,t.times.size()):
		if seconds<t.times[i]:
			return t.path[i-1].lerp(t.path[i],inverse_lerp(t.times[i-1],t.times[i],seconds))
	return t.path[-1]
