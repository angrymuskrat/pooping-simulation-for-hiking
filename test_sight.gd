extends SceneTree
var errors=0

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
	var shots="--preview" in OS.get_cmdline_user_args()
	var sight=lab.mountain.terrain
	check(sight.blocked(Vector3(-1,1,0),Vector3(1,1,0),1,Vector2.ZERO),"trunk")
	check(not sight.blocked(Vector3(-1,1,0),Vector3(1,1,0),0,Vector2.ZERO),"clear")
	check(sight.blocked(Vector3(-1,0.2,0),Vector3(1,0.2,0),0,Vector2(0.55,0)),"ground")
	lab.pick(16,180)
	lab.apply_pose(2,[180,60,28,0],true)
	lab.toggle_sight()
	var panel=lab.sight
	var data=panel.data
	print("rock ",data.view," ",data.privacy," ",data.seen)
	check(data.privacy>0 and data.seen==9 and data.windows.size()==5,"partial cover")
	panel.select(-1)
	check(not lab.rig.visible,"first person")
	panel.select(4)
	check(lab.camera.position.is_equal_approx(data.eyes[4]) and lab.rig.visible,"observer")
	if shots:
		await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image()
		img.save_png("res://../build/trail.png")
		img.get_region(Rect2i(1030,72,410,680)).save_png("res://../build/talk/trail-panel.png")
		for i in 9:
			panel.select(i)
			await RenderingServer.frame_post_draw
			var shot=root.get_texture().get_image()
			shot.get_region(Rect2i(282,140,660,528)).save_jpg("res://../build/talk/trail%d.jpg"%i,0.98)
		lab.apply_pose(3,[0,40,10,8],true)
		lab.pick(16,0)
		lab.toggle_sight()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2i(282,140,660,528)).save_jpg("res://../build/talk/back0.jpg",0.97)
		lab.toggle_sight()
	lab.apply_pose(0,[180,60,46,8],false)
	check(panel.data.privacy==0,"open slope")
	lab.show_mode.start()
	var show_mode=lab.show_mode
	show_mode.paused=true
	show_mode.seek(114)
	check(show_mode.trail.visible and lab.camera.fov==34,"automatic camera")
	show_mode.seek(121)
	check(not show_mode.trail.visible and lab.camera.fov==39,"leave trail")
	show_mode.stop()
	check(panel.visible and lab.camera.fov==34,"restore observer")
	lab.toggle_sight()
	check(lab.rig.visible and lab.camera.fov==39,"reset")
	if shots:
		lab.ranking.open()
		while not lab.ranking.run.done: await process_frame
		lab.ranking.switch_tab(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/ranking-view.png")
	print("sight errors ",errors)
	quit(errors)
