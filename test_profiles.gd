extends SceneTree
var errors=0

func check(ok,msg):
	if not ok:
		errors+=1
		printerr(msg)

func _init():
	call_deferred("run")

func capture(path):
	if "--preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://../build/"+path+".png")==OK,"screenshot")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	lab.choose_weather(1)
	lab.pick(8,0)
	lab.apply_pose(1,[0,40,28,0],true)
	var start=lab.parameters()
	var panel=lab.ranking
	var t=Time.get_ticks_msec()
	panel.open()
	var s=panel.run
	while not s.done: await process_frame
	print("Series ms ",Time.get_ticks_msec()-t," checks ",s.checks," errors ",s.errors)
	if s.errors or s.checks!=360:
		quit(1)
		return
	await capture("t15-ranking")
	for i in [1,2]:
		var suffix=["","men","women"][i]
		check(s.save_summary("res://../build/"+suffix+".csv",i),"summary")
		check(s.save_csv("res://../build/"+suffix+"-trials.csv",i),"trials")
		check(s.limit(i)==(350.0 if i==1 else 182.0),"strength scaling")
		panel.switch_tab(3)
		if i==1: await capture("profiles")
		var e=InputEventMouseButton.new()
		e.pressed=true
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=Vector2(300 if i==1 else 900,584)
		panel._gui_input(e)
		check(panel.selected==5 and panel.profile==i and panel.tab==1 and panel.page==1,"click second page")
		var row=s.rankings[i].poses[5]
		var c=row.cases[1]
		await capture("t15-profile-%d"%i)
		panel.replay()
		check(lab.body==i and lab.flight.profile==i-1 and lab.mode==c.mode,"replay profile")
		check(lab.parameters().slice(2,6)==c.v.map(func(value): return float(value)) and lab.hook_force()==c.hook,"replay coordinates")
		await check_card(lab,c)
		panel.open()
		check(panel.run==s,"reuse")
	panel.switch_tab(0)
	panel.cycle_profile()
	check(panel.profile==3,"no stream")
	var current=panel.site_rows[0].cases[panel.ground]
	panel.replay()
	check(lab.no_stream and lab.body==0 and lab.card.profile==3,"base without stream")
	await check_card(lab,current)
	panel.open()
	panel.cycle_profile()
	for i in panel.site_rows.size():
		if panel.site_rows[i].site==1: panel.selected=i
	panel.sync()
	var tree=panel.site_rows[panel.selected].cases[1]
	panel.replay()
	await check_card(lab,tree)
	await capture("t15-tree")
	panel.open()
	panel.restore()
	check(lab.parameters()==start,"restore after comparison")
	lab.show_mode.start()
	lab.show_mode.paused=true
	while not lab.show_mode.series.tick(100000): await process_frame
	check(not lab.show_mode.series.errors,"legacy comparison")
	lab.show_mode.seek(lab.show_mode.WINNER*lab.show_mode.BEAT+15)
	if "--preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/profiles-show.png")
	lab.show_mode.stop()
	print("Profile failures ",errors)
	quit(1 if errors else 0)

func check_card(lab,c):
	while lab.card.pending: await process_frame
	check(lab.card.nominal.get("boundary")==c.nominal.boundary,"same continuous boundary")
	check(lab.card.reliable.get("last_ok")==c.reliable,"same reliable slope")
	if c.stats!=null: check(lab.card.reliable.last_success==c.stats,"same 400 samples")
	print("Replay ",lab.parameters()," reliable ",c.reliable," limit ",c.nominal.boundary)
