extends RefCounted

const Balance=preload("res://balance.gd")
const UP=Vector3.UP

# About the hands, projected foot moments must enclose zero in the plane
# perpendicular to the required torque. A separating line rules out any hook.
# Return 1 for a witness, -1 for separation, 0 to defer to the full solver.
static func check(p,model):
	if p.support_mode==1:
		var uphill=UP.slide(p.normal).normalized()
		var wall=uphill-p.normal*model.mu
		var pull=(Balance.direction(p,1,0)+Balance.direction(p,1,1))*0.5
		var best=maxf(0.0,wall.dot(pull))*model.limit/(p.kg*9.81)
		return -1 if wall.dot(UP)>best+0.00001 else 0
	var target=(p.com-p.hands).cross(UP)
	if not target.is_finite() or target.length_squared()<0.0001: return 0
	var axis=target.normalized()
	var side=axis.cross(UP)
	var points=Balance.corners(p)
	for i in points.size(): points[i]-=p.hands
	var dirs=Balance.ray_set(p,model.mu,model.rays)
	var a=extreme(points,dirs,side,side)
	var b=extreme(points,dirs,side,-side)
	if a.xy.x< -0.0001 or b.xy.x>0.0001: return -1
	for step in 12:
		var normal=(b.xy-a.xy).orthogonal().normalized()
		if normal.dot(a.xy)>0: normal=-normal
		var c=extreme(points,dirs,side,side*normal.x+UP*normal.y)
		if normal.dot(c.xy)< -0.0001: return -1
		var u=b.xy.cross(c.xy)
		var v=c.xy.cross(a.xy)
		var w=a.xy.cross(b.xy)
		var area=u+v+w
		if absf(area)<1e-10: return 0
		if u/area<0:
			a=c
			continue
		if v/area<0:
			b=c
			continue
		if w/area<0: return 0
		var moment=(a.m*u+b.m*v+c.m*w)/area
		var length=moment.dot(axis)
		if length<0.0001: return 0
		var scale=target.length()/length
		if (moment*scale-target).length()>0.000001: return 0
		var h=UP-(a.f*u+b.f*v+c.f*w)*(scale/area)
		if h.y>=0 and h.length()*p.kg*9.81<=model.limit and h.slide(UP).length()<=model.palm_mu*h.y+model.hook/(p.kg*9.81):
			return 1
		return 0
	return 0

static func extreme(points,dirs,side,q):
	var best=-INF
	var f:Vector3
	var m:Vector3
	for point:Vector3 in points:
		var n=q.cross(point)
		for d:Vector3 in dirs:
			var dot=n.dot(d)
			if dot>best:
				best=dot
				f=d
				m=point.cross(d)
	return {"xy":Vector2(m.dot(side),m.dot(UP)),"m":m,"f":f}
