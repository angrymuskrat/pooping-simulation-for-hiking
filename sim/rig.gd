extends Node3D
const U = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
const WHITE = "f1efdf"
const ORANGE = "e65f26"
const DARK = "29313b"
const MINT = "39ffca"
const GOLD = "ffbe33"
var paints := {}
var annotations := []

func part(mesh: Mesh, p: Vector3, color: String, rot=Basis.IDENTITY):
	var node = MeshInstance3D.new()
	if not paints.has(color):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.68
		if color in [MINT,GOLD,"64818b"]:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paints[color] = mat
	node.mesh = mesh
	node.material_override = paints[color]
	add_child(node)
	if color in [MINT,GOLD]:
		annotations.append(node)
	node.transform = Transform3D(rot,p)
	return node

func box(p,size,c,b=Basis.IDENTITY):
	var m = BoxMesh.new()
	m.size = size
	part(m,p,c,b)

func ball(p,r,c,stretch=Vector3.ONE):
	var m = SphereMesh.new()
	m.radius = r
	m.height = r*2
	m.radial_segments = 24
	m.rings = 12
	part(m,p,c).scale = stretch

func rod(a:Vector3,b:Vector3,r,c,end=-1.0):
	var m = CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if end<0 else end
	m.height = a.distance_to(b)
	m.radial_segments = 24
	return part(m,(a+b)*0.5,c,Basis(Quaternion(U,(b-a).normalized())))

func hinge(p,r):
	ball(p,r,WHITE)
	rod(p-Z*r*1.03,p+Z*r*1.03,r*0.36,DARK)

func show_guides(enabled):
	for node in annotations:
		node.visible=enabled

func slope_indicator(p):
	var uphill = U.slide(p.normal)
	if uphill.length()>0.0001:
		uphill=uphill.normalized()
		var center = p.sole*Vector3(-0.51,0.075,0.45)
		rod(center-uphill*0.19,center+uphill*0.10,0.013,MINT)
		rod(center+uphill*0.10,center+uphill*0.23,0.055,MINT,0.0)

func draw_pose(p,mode):
	slope_indicator(p)
	if p.issue!="":
		return
	var spine = (p.chest-p.hip).normalized()
	ball(p.hip,0.121,DARK,Vector3(1,1,1.42*p.BREADTH[p.body]/p.BREADTH[1]))
	rod(p.hip,p.chest,0.116,ORANGE,0.154).scale.z=1.16
	rod(p.hip+spine*0.109,p.hip+spine*0.126,0.13,DARK).scale.z=1.16
	rod(p.chest,p.head,0.061,DARK)
	ball(p.head,0.113,WHITE,Vector3(1,1.26,0.87))
	rod(p.limbs[0][4],p.limbs[1][4],0.088,ORANGE)
	for leg in p.limbs:
		var h = leg[0]
		var k = leg[1]
		var a = leg[2]
		var f = leg[3]
		var s = leg[4]
		var e = leg[5]
		var w = leg[6]
		rod(h,k,0.095,DARK,0.071)
		rod(k,a,0.067,"384654",0.043)
		hinge(k,0.075)
		hinge(a,0.052)
		box(f+p.sole*Vector3(0.055,0.025,0),Vector3(0.287,0.032,0.116),"191d23",p.sole)
		for i in 8:
			box(f+p.sole*Vector3(-0.081+i*0.039,0.009,0),Vector3(0.027,0.018,0.12),"11171e",p.sole)
		rod(f+p.sole.y*0.055,a+p.sole.y*0.043,0.067,DARK,0.057)
		ball(a+p.sole.x*0.151,0.047,DARK,Vector3(1,0.89,1))
		rod(a-p.sole.x*0.062,a+p.sole.x*0.16,0.062,DARK,0.043)
		rod(s,e,0.06,WHITE,0.046)
		rod(e,w,0.048,WHITE,0.029)
		hinge(s,0.067)
		hinge(e,0.051)
		ball(w,0.042,WHITE,Vector3(1.43,1,1.12))
		if mode>=2:
			for j in 4:
				var finger=w+Z*(j-1.5)*0.019-U*0.029
				rod(finger+X*0.012,finger+X*(0.092-absf(j-1.4)*0.009),0.012,WHITE,0.008)
		elif mode==1:
			for j in 4:
				var finger=w+U*(j-1.5)*0.022+Z*signf(w.z)*0.009
				rod(finger,finger+X*0.087,0.013,WHITE,0.011)
				rod(finger+X*0.087,finger+X*0.115-Z*signf(w.z)*0.023,0.012,WHITE,0.009)
		if mode>0:
			ball(w+U*0.043,0.013,MINT)
	ball(p.foot_point+U*0.012,0.018,GOLD)
