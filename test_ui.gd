extends SceneTree

var errors := 0

func check(ok: bool, what: String):
	if not ok:
		printerr(what)
		errors+=1

func _init():
	call_deferred("run")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	for i in 4:
		lab.tabs[i].pressed.emit()
		check(lab.mode==i and lab.pose.issue=="","mode")
		lab.sliders[0].value=16
		lab.sliders[1].value=90
		check(abs(lab.pose.knee_angle(0)-lab.pose.knee_angle(1))>1.0,"cross slope")
		lab.sliders[1].value=0
		check(abs(lab.pose.knee_angle(0)-lab.pose.knee_angle(1))<0.01,"symmetry")
		await process_frame
	lab.sliders[2].value=68
	lab.sliders[3].value=55
	check(lab.pose.issue!="" and lab.rig.visible,"hold invalid")
	lab.select(3)
	check(lab.pose.issue=="","restore")
	lab.pick(8,90)
	check(lab.result.state=="ok" and lab.result.effort>200,"rear force")
	lab.toggle_support()
	check(lab.result.state=="edge","no hands")
	lab.toggle_support()
	lab.cap.value=100
	check(lab.info[0].text=="Выше лимита","limit")
	lab.select(0)
	lab.pick(24,90)
	check(lab.result.state=="slip","wet")
	lab.toggle_soil()
	check(lab.result.state=="ok","dry")
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=Vector2(119,56)
	lab.chart._gui_input(click)
	check(lab.sliders[0].value==20 and lab.sliders[1].value==90,"chart click")
	for i in 500:
		if not lab.chart.active: break
		await process_frame
	check(lab.chart.data.size()==400 and lab.chart.curve.size()==31,"map complete")
	var event=InputEventKey.new()
	event.pressed=true
	event.keycode=KEY_F
	lab._unhandled_input(event)
	check(lab.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"side view")
	event.keycode=KEY_R
	lab._unhandled_input(event)
	check(lab.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"return")
	lab.cap.value=350
	lab.pick(8,90)
	lab.select(1)
	lab.sliders[2].value=49
	var saved=lab.parameters()
	lab.search.open()
	while lab.search.running: await process_frame
	for i in 4:
		var opt=lab.search.opt
		lab.search.rows[i].apply.pressed.emit()
		check(not lab.search.visible and lab.mode==i,"apply")
		check(lab.result.state=="ok" and abs(lab.result.effort-opt.best[i].hands)<0.001,"reproduce")
		lab.search.open()
		check(lab.search.opt==opt,"preserve")
	lab.search.undo()
	check(lab.parameters()==saved,"undo")
	lab.search.open()
	lab.search.lock_angle.button_pressed=true
	while lab.search.running: await process_frame
	for r in lab.search.opt.best: check(r.v[0]==90,"heading")
	lab.search.close()
	print("Controls: ",errors," errors")
	quit(1 if errors else 0)
