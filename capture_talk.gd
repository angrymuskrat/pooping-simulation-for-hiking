extends SceneTree

func _init():
	call_deferred("record")

func record():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var p=lab.show_mode
	p.start()
	p.paused=true
	p.self_modulate.a=0
	var folder="res://../build/talk/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for track in ["title","slope","rotation","front","rear","tree","tear","strong","final"]:
		if "--final-only" in OS.get_cmdline_user_args() and track!="final": continue
		var still=track in ["title","front","final"]
		var count=1 if still else 216
		for i in count:
			var u=float(i)/215
			match track:
				"title": p.seek(11)
				"slope": p.seek(40+u*27)
				"rotation": p.seek(80+u*19.98)
				"front": p.seek(114)
				"rear": p.seek(120+u*19)
				"tree": p.seek(150+u*29)
				"tear": p.seek(190+u*29)
				"strong": p.seek(220+u*19)
				"final": p.seek(178)
			if track=="title":
				lab.clean_view=false
				lab.orbit=-0.32
			if track=="final":
				lab.orbit=-0.46
				lab.marker.hide()
			if track=="slope" or track=="rotation":
				lab.orbit=0.36*sin(4*u)
			if track not in ["tear","strong"]:
				lab.zoom=3.92
				lab.update_camera()
			await RenderingServer.frame_post_draw
			var img=root.get_texture().get_image()
			if img.get_width()!=1440:
				printerr(img.get_size())
				quit(1)
				return
			var frame=img.get_region(Rect2i(0,40,1000,800))
			if frame.save_jpg(folder+track+"%03d.jpg"%i,0.96)!=OK:
				quit(2)
				return
		print(track)
	quit()
