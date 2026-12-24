extends SceneTree
var errors=0

func check(ok):
	if not ok: errors+=1

func _init():
	call_deferred("run")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var shots="--preview" in OS.get_cmdline_user_args()
	lab.toggle_pelvis()
	for p in [[1,24,0,40,46,-8],[0,16,180,60,46,8],[2,16,180,60,28,0],[3,16,90,40,10,8]]:
		lab.pick(p[1],p[2])
		lab.apply_pose(p[0],p.slice(2),true)
		check(lab.pose.issue=="")
		if p[0]==1:
			check(absf(lab.pose.trunk_thigh(0)-30.309)<0.002)
			check(absf(lab.pose.squat_gap()-7.809)<0.002)
		if p[0]==3: check(lab.pose.trunk_thigh(0)!=lab.pose.trunk_thigh(1))
		if shots:
			await RenderingServer.frame_post_draw
			var img=root.get_texture().get_image()
			if p[0]==1:
				img.save_png("res://../build/pelvis.png")
				img.get_region(Rect2i(1030,72,410,680)).save_png("res://../build/talk/pelvis.png")
			if p[0] in [0,2]:
				img.get_region(Rect2i(284,132,660,528)).save_jpg("res://../build/talk/place%d.jpg"%p[0],0.97)
	lab.toggle_pelvis()
	lab.show_mode.start()
	lab.show_mode.paused=true
	lab.show_mode.seek(175)
	check(lab.show_mode.anatomy.visible)
	lab.show_mode.seek(162)
	check(not lab.show_mode.anatomy.visible)
	lab.show_mode.stop()
	print("pelvis failures ",errors)
	quit(errors)
