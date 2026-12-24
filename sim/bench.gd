extends Node3D
const UP=Vector3.UP
const Model=preload("res://paper_model.gd")
var camera=Camera3D.new()
var paper=ShaderMaterial.new()
var punch=Node3D.new()
var lower=Node3D.new()
var cover=Node3D.new()
var lower_cover=Node3D.new()
var steel=StandardMaterial3D.new()
var sheet_node
var cut=true
var yaw=0.07
var pitch=0.40

func mesh(parent,geometry,mat,point=Vector3.ZERO):
	var node=MeshInstance3D.new()
	node.mesh=geometry
	node.material_override=mat
	parent.add_child(node)
	node.position=point
	return node

func tube(parent,p,r,h,mat,bevel=1.0):
	var m=CylinderMesh.new()
	m.top_radius=r*bevel
	m.bottom_radius=r
	m.height=h
	m.radial_segments=72
	return mesh(parent,m,mat,p)

func ring(parent,from,to,y):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev=[]
	for i in 97:
		var theta=lerpf(from,to,i/96.0)
		var d=Vector3(sin(theta),0,cos(theta))
		var row=[]
		for pair in [[1.,0.],[1.21,0.],[1.22,0.01],[1.22,0.116],[1.21,0.126],[1.01,0.126],[1.,0.116]]:
			row.append(d*pair[0]+UP*(y+pair[1]))
		if i>0:
			for j in row.size():
				var k=(j+1)%row.size()
				for v in [prev[j],prev[k],row[j],row[j],prev[k],row[k]]:
					st.add_vertex(v)
		if i==0 or i==96:
			for j in range(1,row.size()-1):
				for v in [row[0],row[j],row[j+1]] if i==0 else [row[0],row[j+1],row[j]]:
					st.add_vertex(v)
		prev=row
	st.generate_normals()
	mesh(parent,st.commit(),steel)

func make_sheet():
	# Radial grid. The sector seams coincide until the probe punctures the sheet.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index=0
	for layer in Model.MAX_COUNT:
		for sector in 8:
			for j in 17:
				var u=j/16.0
				var a=(sector+u)*TAU/8
				var d=Vector3(cos(a),0,sin(a))
				var extent=1.32/maxf(absf(d.x),absf(d.z))
				for i in 41:
					st.set_uv(Vector2(u,i/40.0))
					st.set_uv2(Vector2(layer,0))
					st.set_normal(UP)
					st.add_vertex(d*maxf(0.00001,extent*i/40.0))
					if i>0 and j>0:
						for k in [-42,-41,-1,-1,-41,0]: st.add_index(index+k)
					index+=1
	paper.shader=preload("res://art/paper.gdshader")
	sheet_node=mesh(self,st.commit(),paper)
	sheet_node.extra_cull_margin=1.5

func build():
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("c4d2df")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e1eeff")
	env.ambient_light_energy=0.60
	camera.environment=env
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=3.12
	add_child(camera)
	set_camera()
	var light=DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees=Vector3(-52,-32,0)
	light.light_energy=0.82
	light.shadow_enabled=true
	light.shadow_bias=0.16
	light.shadow_normal_bias=1.6
	light.directional_shadow_max_distance=12
	light.shadow_blur=1.65
	var fill=DirectionalLight3D.new()
	add_child(fill)
	fill.rotation_degrees=Vector3(-21,125,0)
	fill.light_energy=0.21
	steel.albedo_color=Color("a7b3bd")
	steel.metallic=0.32
	steel.roughness=0.33
	steel.cull_mode=BaseMaterial3D.CULL_DISABLED
	var dark=StandardMaterial3D.new()
	dark.albedo_color=Color("344555")
	var orange=StandardMaterial3D.new()
	orange.albedo_color=Color("de632c")
	orange.roughness=0.41
	add_child(punch)
	add_child(lower)
	add_child(cover)
	lower.add_child(lower_cover)
	tube(punch,UP*1.50,0.18,2.64,orange)
	var tip=SphereMesh.new()
	tip.radius=0.18
	tip.height=0.36
	mesh(punch,tip,orange,UP*0.18)
	ring(self,0.79,TAU-0.79,0.004)
	ring(cover,-0.79,0.79,0.004)
	ring(lower,0.79,TAU-0.79,-0.132)
	ring(lower_cover,-0.79,0.79,-0.132)
	for a in [0.96,2.11,3.14,4.17,5.32]:
		var p=Vector3(sin(a),0,cos(a))*1.113
		tube(self,p-UP*0.53,0.069,0.79,steel)
		tube(self,p-UP*0.92,0.084,0.052,dark)
		tube(self,p+UP*0.14,0.048,0.022,steel,0.81)
		tube(self,p+UP*0.152,0.022,0.003,dark).mesh.radial_segments=6
	var base=PlaneMesh.new()
	base.size=Vector2(45,45)
	var pale=StandardMaterial3D.new()
	pale.albedo_color=Color("9faebd")
	mesh(self,base,pale,-UP*0.95)
	var grid=ImmediateMesh.new()
	grid.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-30,31):
		grid.surface_add_vertex(Vector3(i*0.33,0,-10))
		grid.surface_add_vertex(Vector3(i*0.33,0,10))
		grid.surface_add_vertex(Vector3(-10,0,i*0.33))
		grid.surface_add_vertex(Vector3(10,0,i*0.33))
	grid.surface_end()
	var ink=StandardMaterial3D.new()
	ink.albedo_color=Color("b8c5ce")
	mesh(self,grid,ink,-UP*0.949).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	make_sheet()

func set_camera():
	var dir=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var target=-UP*0.11+UP.cross(dir).normalized()*camera.size*0.228
	camera.position=target+dir*6
	camera.look_at(target)

func update_model(m):
	cover.visible=not cut
	lower_cover.visible=not cut
	lower.position.y=-(m.count-1)*0.026
	var sag=m.deflection()*0.02
	paper.set_shader_parameter("layers",float(m.count))
	paper.set_shader_parameter("water",m.wet)
	paper.set_shader_parameter("displacement",sag)
	paper.set_shader_parameter("torn",m.opening)
	paper.set_shader_parameter("section",cut)
	punch.position.y=-sag-smoothstep(0.0,1.0,m.opening)*0.32
