extends SceneTree
func _init():
	call_deferred("run")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var show_mode=lab.show_mode
	show_mode.start()
	show_mode.paused=true
	for i in 144:
		if "--single" in OS.get_cmdline_user_args() and i!=36: continue
		show_mode.seek(88.0+i/12.0)
		await RenderingServer.frame_post_draw
		var frame=root.get_texture().get_image()
		if i==36: frame.save_png("res://../build/flight.png")
		frame.get_region(Rect2i(190,140,720,576)).save_jpg("res://../build/talk/flight%03d.jpg"%i,0.97)
	show_mode.stop()
	quit()
