extends Node3D
# All scenery is generated once. Pose updates only move the local contact plane.
const Params=preload("res://parameters.gd")
const SURFACE=preload("res://art/surface.gdshader")
const SKY=preload("res://art/valley.gdshader")
const FOREST=preload("res://art/forest.png")
const ALPINE=preload("res://art/alpine.png")
const ATLAS=preload("res://art/atlas.png")
const U=Vector3.UP
var rng=RandomNumberGenerator.new()
var soil_node
var woods=Node3D.new()
var stones=Node3D.new()
var props=[]
var mats=[]
var sky=ShaderMaterial.new()
var terrain=preload("res://terrain.gd").new()
var last=-1
var diagram=MeshInstance3D.new()
var st
var ground_color=Color.WHITE

func material(kind):
	var m=ShaderMaterial.new()
	m.shader=SURFACE
	m.set_shader_parameter("atlas",ATLAS)
	m.set_shader_parameter("kind",kind)
	mats.append(m)
	return m

func surface():
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func triangle(a,b,c,col,normal=null):
	var n=(b-a).cross(c-a).normalized() if normal==null else normal
	if n.y<0: n=-n
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)

func commit(parent,kind):
	var node=MeshInstance3D.new()
	node.mesh=st.commit()
	node.material_override=material(kind)
	node.extra_cull_margin=2
	parent.add_child(node)
	return node

func ground(x,z):
	return terrain.ground(x,z)

func land():
	surface()
	var prev=[]
	for j in range(-65,66):
		var row=[]
		for i in range(-65,66):
			var x=i*(0.059+abs(i)*0.0007)
			var z=j*(0.059+abs(j)*0.0007)
			var p=Vector3(x,ground(x,z),z)
			if i> -65 and j> -65:
				triangle(prev[i+64],row[-1],p,ground_color)
				triangle(prev[i+64],p,prev[i+65],ground_color)
			row.append(p)
		prev=row
	soil_node=commit(self,0)

func ring(center,rx,rz,count,roughness,phase=0.0,shape=1.0):
	var points=[]
	for i in count:
		var a=TAU*i/count+phase
		var r=rng.randf_range(1-roughness,1+roughness)
		points.append(center+Vector3(signf(cos(a))*pow(absf(cos(a)),shape)*rx*r,0,signf(sin(a))*pow(absf(sin(a)),shape)*rz*r))
	return points

func link(a,b,tint):
	for i in a.size():
		var j=(i+1)%a.size()
		triangle(a[i],b[i],a[j],tint)
		triangle(a[j],b[i],b[j],tint)

func stone(p,w,h,d,prop=false):
	var tint=Color.WHITE*rng.randf_range(0.61,1.08)
	var count=12 if prop else 7
	var a=ring(p-U*h*0.49,w,d,count,0.12,0,0.60)
	if prop:
		# Extend the buried skirt without moving the hand contact surface.
		var base=a[0].y
		for point in a:
			base=minf(base,ground(point.x,point.z)-Vector2(point.x,point.z).length()*tan(deg_to_rad(Params.MAX_SLOPE_DEG)))
		var skirt=a.duplicate()
		for i in count: skirt[i].y=base-0.05
		link(skirt,a,tint)
	var b=ring(p+U*h*0.12,w*1.07,d*1.06,count,0.11,0.03,0.60)
	var c=ring(p+U*h*0.39,w*0.96,d*0.95,count,0.09,0,0.60)
	var top=ring(p+U*h*0.50,w*0.83,d*0.79,count,0.035,0,0.62)
	link(a,b,tint)
	link(b,c,tint)
	link(c,top,tint)
	for i in count: triangle(top[i],top[(i+1)%count],p+U*h*0.50,tint,U)

func scatter(parent,forest):
	surface()
	for i in (260 if forest else 705):
		var a=rng.randf()*TAU
		var r=rng.randf_range(0.55,5.3)
		var x=cos(a)*r
		var z=sin(a)*r
		var w=0.012+pow(rng.randf(),4)*minf(0.49,(r-0.42)*0.105)
		if r<1.6 and abs(z)<0.52: continue
		stone(Vector3(x,ground(x,z)-w*0.08,z),w,w*rng.randf_range(0.55,1.7),w*rng.randf_range(0.65,1.38))
	commit(parent,1)

func grass():
	surface()
	for i in 2350:
		var a=rng.randf()*TAU
		var r=rng.randf_range(0.68,4.2)
		var x=cos(a)*r
		var z=sin(a)*r
		if abs(z)<0.37 and abs(x)<0.71: continue
		var p=Vector3(x,ground(x,z)-0.02,z)
		var h=rng.randf_range(0.045,0.13)
		var tint=Color("657428").lerp(Color("bec362"),rng.randf())
		for j in 7:
			var dir=Vector3.RIGHT.rotated(U,rng.randf()*TAU)
			var root=p+dir*0.028
			var blade=dir.cross(U)*0.006
			var tip=root+U*h*rng.randf_range(0.49,1.0)+dir*h*0.44
			triangle(root-blade,root+blade,tip,tint,U)
	commit(woods,3)

func spruces():
	# Ring of needle silhouettes beyond the camera orbit, with a valley opening.
	var needles=StandardMaterial3D.new()
	needles.albedo_texture=preload("res://art/spruce.png")
	needles.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	needles.alpha_scissor_threshold=0.46
	needles.cull_mode=BaseMaterial3D.CULL_DISABLED
	needles.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	needles.vertex_color_use_as_albedo=true
	surface()
	for i in 135:
		var a=TAU*i/135.0-0.32
		var radius=rng.randf_range(6.7,11.8)
		var axis=Vector3(sin(a),0,-cos(a))
		var p=axis*radius
		p.y=ground(p.x,p.z)-1.4
		var side=axis.cross(U)
		var h=-p.y+rng.randf_range(-1.6,2.4)
		if axis.z<0 and absf(sin(a+0.32))<0.32:
			h=-p.y-rng.randf_range(0.25,1.8)
		if i in [11,123]: h=-p.y+3.4
		var w=h*rng.randf_range(0.19,0.25)
		var color=Color(0.77,0.88,0.86)*rng.randf_range(0.72,1.10)
		for uv in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]:
			st.set_color(color)
			st.set_uv(uv)
			st.add_vertex(p+side*(2*uv.x-1)*w+U*h*(1-uv.y))
	var belt=MeshInstance3D.new()
	belt.mesh=st.commit()
	belt.material_override=needles
	belt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	woods.add_child(belt)

func birches():
	# Vertical trunks and forks outside the camera's five-metre orbit.
	var bark=material(2)
	var branch_material=StandardMaterial3D.new()
	branch_material.albedo_color=Color("4b4038")
	surface()
	for a in [0.66,0.84,1.05,1.55,2.1,2.3,2.87,3.54,4.14,4.37,5.07]:
		var p=Vector3(sin(a),0,-cos(a))*rng.randf_range(5.9,7.3)
		p.y=ground(p.x,p.z)-0.6
		var radius=rng.randf_range(0.078,0.16)
		var trunk=MeshInstance3D.new()
		var cylinder=CylinderMesh.new()
		cylinder.height=9
		cylinder.bottom_radius=radius
		cylinder.top_radius=radius*0.4
		trunk.mesh=cylinder
		trunk.material_override=bark
		trunk.position=p+U*4.5
		trunk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		woods.add_child(trunk)
		for i in 6:
			var b=MeshInstance3D.new()
			var twig=CylinderMesh.new()
			twig.height=rng.randf_range(0.4,1.5)
			twig.bottom_radius=0.034
			twig.top_radius=0.005
			b.mesh=twig
			b.material_override=branch_material
			var dir=(Vector3.RIGHT.rotated(U,rng.randf()*TAU)+U*rng.randf_range(0.4,1.6)).normalized()
			b.transform=Transform3D(Basis(Quaternion(U,dir)),p+U*(3.0+0.67*i)+dir*twig.height*0.5)
			woods.add_child(b)
			for j in 16:
				var tip=b.position+dir*twig.height*rng.randf_range(-0.3,0.50)
				var reach=Vector3.RIGHT.rotated(U,rng.randf()*TAU)*rng.randf_range(0.18,0.58)
				var length=rng.randf_range(0.12,0.5)
				var previous=tip
				for k in 15:
					var t=(k+1)/15.0
					var leaf=tip+reach*t-U*length*t*t
					var w=Vector3.RIGHT.rotated(U,rng.randf()*TAU)*0.024
					var color=Color("142b09").lerp(Color("718832"),rng.randf())
					var point=leaf+Vector3.RIGHT.rotated(U,rng.randf()*TAU)*0.074-U*0.045
					var mid=leaf.lerp(point,0.42)
					triangle(previous-w*0.13,previous+w*0.13,leaf,Color("3c371b"),U)
					triangle(mid-w,mid+w,leaf,color,U)
					triangle(mid-w,mid+w,point,color,U)
					previous=leaf
	commit(woods,4)

func build(env):
	rng.seed=739
	add_child(woods)
	add_child(stones)
	land()
	scatter(stones,false)
	scatter(woods,true)
	grass()
	spruces()
	birches()
	props.append(null)
	var trunk=MeshInstance3D.new()
	var cylinder=CylinderMesh.new()
	cylinder.height=5.0
	cylinder.bottom_radius=0.103
	cylinder.top_radius=0.061
	trunk.mesh=cylinder
	trunk.material_override=material(2)
	trunk.position=Vector3(0.396,1.93,0)
	add_child(trunk)
	props.append(trunk)
	for i in [2,3]:
		surface()
		var p=Vector3(0.896,0.658,0) if i==2 else Vector3(-0.926,0.538,0)
		stone(p-U*0.71,0.317,1.42,0.472,true)
		props.append(commit(self,5))
	sky.shader=SKY
	env.sky=Sky.new()
	env.sky.sky_material=sky
	env.background_mode=Environment.BG_SKY
	var lines=ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-20,21):
		var f=i*0.1
		lines.surface_add_vertex(Vector3(f,0,-1))
		lines.surface_add_vertex(Vector3(f,0,1))
		if abs(i)<=10:
			lines.surface_add_vertex(Vector3(-2,0,f))
			lines.surface_add_vertex(Vector3(2,0,f))
	lines.surface_end()
	diagram.mesh=lines
	var ink=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color=Color("506676")
	diagram.material_override=ink
	add_child(diagram)

func profile(enabled):
	diagram.visible=enabled
	soil_node.visible=not enabled
	woods.visible=not enabled and last==1
	stones.visible=not enabled and last!=1

func configure(p,mode,hook=0.0):
	if mode>=2: props[mode].material_override.set_shader_parameter("hook",hook)
	diagram.basis=p.sole
	var forest=mode==1
	if last!=mode:
		woods.visible=forest
		stones.visible=not forest
		for i in range(1,4): props[i].visible=i==mode
		sky.set_shader_parameter("landscape",FOREST if forest else ALPINE)
		sky.set_shader_parameter("angle",0.26 if forest else 0.31)
		last=mode
	for m in mats:
		m.set_shader_parameter("rise",-Vector2(p.normal.x,p.normal.z)/p.normal.y)
	var mat=soil_node.material_override
	mat.set_shader_parameter("forest",forest)
	mat.set_shader_parameter("heel",Vector2(p.sole.z.x,p.sole.z.z)*0.205)
	mat.set_shader_parameter("support",Vector2([20.0,0.396,0.896,-0.926][mode],0))
	mat.set_shader_parameter("support_size",0.12 if forest else 0.35)
