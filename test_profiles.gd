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
	var panel=lab.ranking
	panel.open()
	var s=panel.run
	while not s.tick(500000): pass
	check(s.checks==22560,"all bodies")
	for i in [1,2]:
		var suffix=["","men","women"][i]
		s.profile=i
		s.finish()
		check(s.save_summary("res://../build/"+suffix+".csv"),"summary")
		check(s.save_csv("res://../build/"+suffix+"-trials.csv"),"trials")
	s.profile=0
	s.finish()
	check(not s.errors and s.rankings.size()==4,"profiles")
	for profile in [1,2]:
		var book=s.rankings[profile]
		check(book.rows.size()==20 and book.poses.size()==4 and book.sites.size()==3,"groups")
		check(book.poses[0].successes==32 and book.poses[0].mode==1,"winner")
		check(book.poses[0].v==([0,40,46,-8] if profile==1 else [0,40,28,0]),"winner geometry")
		check(book.poses[0].effort==(330 if profile==1 else 196),"winner load")
		check(s.limit(profile)==(350.0 if profile==1 else 182.0),"strength scaling")
		for r in book.rows:
			check(r.v==r.stages[2].v and r.jet==r.risks[profile+1],"matching profile")
			check(r.stages[2].trials.size()==32,"held out")
		panel.switch_tab(3)
		if "--preview" in OS.get_cmdline_user_args() and profile==1:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../build/profiles.png")
		var e=InputEventMouseButton.new()
		e.pressed=true
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=Vector2(300 if profile==1 else 900,310 if profile==1 else 575)
		panel._gui_input(e)
		check(panel.selected==1 and panel.profile==profile and panel.tab==profile-1,"click")
		panel.replay()
		print("Replay ",lab.flight.profile," ",lab.parameters()," expected ",book.poses[1].v)
		check(lab.body==profile and lab.flight.profile==profile-1 and lab.mode==book.poses[1].mode,"replay profile")
		for k in 4:
			check(lab.sliders[k+1].value==book.poses[1].v[k],"replay slider %d"%k)
		panel.open()
	panel.close()
	lab.show_mode.start()
	lab.show_mode.paused=true
	lab.show_mode.series=s
	lab.show_mode.seek(335)
	if "--preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/profiles-show.png")
	lab.show_mode.stop()
	print("Profile failures ",errors)
	quit(errors)
