extends RefCounted

# Same height function as the terrain mesh plus the shader's local slope.
var noise=FastNoiseLite.new()
const TRACK=9
const COLS=13
const ROWS=5
const RANGE_M=5.0
const PARTS=["Голова","Грудь","Таз","Колено Л","Колено П"]

func _init():
	noise.seed=106
	noise.frequency=1.48

func ground(x,z):
	var r=Vector2(x,z).length()
	var wave=noise.get_noise_2d(x,z)*0.23+0.065*sin(x*1.7+z*2.7)
	return smoothstep(0.55,2.4,r)*wave-maxf(0,r-1.6)*0.48-maxf(0,r-3.1)*0.34

func height(q:Vector3,rise:Vector2):
	var v=Vector2(q.x,q.z)
	return ground(q.x,q.z)+v.dot(rise)*(1-smoothstep(1.13,3.8,v.length()))

func blocked(a:Vector3,b:Vector3,mode:int,rise:Vector2)->bool:
	# The handholds stay vertical when the slope changes. Approximate the
	# trunk by a cylinder and the load-bearing core of each rock by a box.
	var d=b-a
	if mode==1:
		var v=Vector2(d.x,d.z)
		var offset=Vector2(a.x-0.396,a.z)
		var t=clampf(-offset.dot(v)/maxf(0.000001,v.length_squared()),0,1)
		if (offset+t*v).length()<0.09 and a.y+t*d.y<4.43: return true
	elif mode>=2:
		var center=Vector3(0.896,0.658,0) if mode==2 else Vector3(-0.926,0.538,0)
		if AABB(center-Vector3(0.27,1.42,0.4),Vector3(0.54,1.42,0.8)).intersects_segment(a,b)!=null: return true
	var steps=ceili(d.length()/0.09)
	for k in range(1,steps):
		var q=a+d*(float(k)/steps)
		if q.y<=height(q,rise): return true
	return false

func sample(p,mode,yaw):
	var rise=-Vector2(p.normal.x,p.normal.z)/p.normal.y
	var down=Vector3(-cos(deg_to_rad(yaw)),0,-sin(deg_to_rad(yaw)))
	var across=down.cross(Vector3.UP)
	var targets=[p.head,p.chest,p.hip,p.limbs[0][1],p.limbs[1][1]]
	var eyes=[]
	var masks=[]
	var hidden=0
	var seen=0
	for i in TRACK:
		var eye=down*3.8+across*(i-4)*0.5
		eye.y=height(eye,rise)+1.65
		eyes.append(eye)
		var mask=[]
		for point in targets:
			var covered=blocked(eye,point,mode,rise)
			mask.append(covered)
			hidden+=int(covered)
		masks.append(mask)
		seen+=int(false in mask)
	var windows=[]
	var clear=0
	for j in ROWS:
		var row=[]
		var tilt=deg_to_rad(8-8*j)
		for i in COLS:
			var a=deg_to_rad((i-6)*10)
			var ray=Vector3(cos(a)*cos(tilt),sin(tilt),sin(a)*cos(tilt))
			var free=not blocked(p.head,p.head+ray*RANGE_M,mode,rise)
			row.append(free)
			clear+=int(free)
		windows.append(row)
	return {"view":100.0*clear/(COLS*ROWS),"privacy":100.0*hidden/(TRACK*targets.size()),"seen":seen,"eyes":eyes,"masks":masks,"windows":windows}
