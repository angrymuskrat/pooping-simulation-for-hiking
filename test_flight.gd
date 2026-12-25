extends SceneTree
const Params=preload("res://parameters.gd")
var errors=0
const Flight=preload("res://flight.gd")

func check(ok,msg):
	if not ok:
		printerr(msg)
		errors+=1

func _init():
	call_deferred("run")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	lab.pick(0,0)
	lab.apply_pose(0,[0,60,46,8],false)
	var f=Flight.new(lab.pose,0,Params.DRY)
	var straight=f.loads()[4]
	check(absf(straight.air-sqrt(2*(0.6-0.13-Flight.R)/Flight.G))<0.0001,"flat flight")
	check(straight.distance==0,"flat rest")
	for i in 2:
		var t=f.trace(lab.pose.limbs[i][3]+Vector3.UP*0.4,Vector3.ZERO,true)
		check(t.hit==i+1 and t.distance==0,"shoe")
	lab.pick(16,135)
	lab.toggle_flight()
	var panel=lab.flight
	for i in 2:
		panel.choose(i)
		print(i," cargo ",panel.cargo.map(func(t):return t.hit)," jets ",panel.stream.map(func(t):return t.hit))
		check(Flight.count_hits(panel.cargo)==9,"slope")
		check(Flight.count_hits(panel.stream)==[2,4][i],"profile")
		for t in panel.cargo+panel.stream:
			check(Flight.at(t,10).is_equal_approx(t.path[-1]),"end")
	var wet=Flight.new(lab.pose,0,Params.WET)
	var dry=Flight.new(lab.pose,0,Params.DRY)
	check(wet.loads()[4].distance>dry.loads()[4].distance,"resistance")
	panel.choose(2)
	check(panel.stream.is_empty(),"off")
	lab.toggle_pelvis()
	check(not panel.visible and lab.pelvis.visible,"switch")
	lab.toggle_flight()
	panel.choose(0)
	if "--preview" in OS.get_cmdline_user_args():
		panel.step_trial(1)
		lab.orbit=0.82
		lab.pitch=0.53
		lab.zoom=3.65
		lab.update_camera()
		panel.clock=2
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/flight-ui.png")
		lab.ranking.open()
		while not lab.ranking.run.done: await process_frame
		lab.ranking.switch_tab(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/ranking-flight.png")
		lab.ranking.close()
	panel.angle.value=10
	check(panel.stream!=wet.jets(14,50),"custom")
	lab.toggle_flight()
	print("Flight failures ",errors)
	quit(errors)
