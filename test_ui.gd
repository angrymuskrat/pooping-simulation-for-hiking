extends SceneTree
const Params=preload("res://parameters.gd")

var errors := 0

func check(ok: bool, what: String):
	if not ok:
		printerr(what)
		errors+=1

func _init():
	call_deferred("run")

func search_trial(opt,i,v):
	return opt.model.evaluate(opt.pose_at(i,v))

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	check(lab.cap.value==Params.HAND_BASE_N,"initial hand limit")
	for control in [lab.cap,lab.ranking.cap]:
		check(control.min_value==Params.HAND_MIN_N and control.max_value==Params.HAND_MAX_N
			and control.step==Params.HAND_STEP_N,"hand limit range")
	check(lab.ankle.min_value==30 and lab.ankle.max_value==50 and lab.ankle.value==40,"ankle range")
	var control=[45,46,12,0]
	lab.pick(18,45)
	lab.apply_pose(1,control,true)
	var ref=lab.Balance.solve(lab.pose,1,Params.WET.mu,true,64)
	lab.search.open()
	var control_trial=search_trial(lab.search.opt,1,control)
	lab.search.close()
	var control_series=preload("res://series.gd").new(lab.cap.value)
	for r in [lab.result,lab.chart.sample(18,45),control_trial]:
		check(r.get("state")=="ok" and absf(r.effort-ref.effort)<=0.05*ref.effort,"cone across editor, map and search")
	var measured=control_series.measure(1,control,18,Params.WET,true)
	check(measured.state=="ok" and absf(measured.hands-ref.effort)<=0.05*ref.effort,"cone in series")
	var v=[0,40,46,-8]
	lab.pick(30,0)
	lab.apply_pose(1,v,true)
	for angle in [40,50,30,40]:
		lab.ankle.value=angle
		var expected="ok" if angle==50 else "invalid"
		var cell=lab.chart.sample(30,0)
		lab.search.open()
		var candidate=search_trial(lab.search.opt,1,v)
		lab.search.close()
		var series=preload("res://series.gd").new(lab.cap.value,lab.weather,0.0,angle)
		var trial=series.measure(1,v,30,lab.weather,true)
		check(lab.result.state==expected and cell.state==expected and trial.state==expected,"same ankle rule %d"%angle)
		check((not candidate.holds)==(expected=="invalid"),"search ankle %d"%angle)
		if expected=="invalid":
			check(lab.reason.text==trial.reason and cell.reason==trial.reason and trial.reason.contains("Голеностоп"),"same ankle reason")
	lab.pick(15,45)
	var high=[45,68,10,-12]
	lab.apply_pose(0,high,false)
	var high_cell=lab.chart.sample(15,45)
	var high_trial=preload("res://series.gd").new(lab.cap.value).measure(0,high,15,lab.weather,false)
	lab.search.open()
	check(not search_trial(lab.search.opt,0,high).holds,"knee in search")
	lab.search.close()
	check(lab.result.state=="invalid" and lab.reason.text.contains("Колено") and high_cell==lab.result and high_trial==lab.result,"same knee rejection")
	lab.select(0)
	lab.pick(24,90)
	check(lab.friction.min_value==0.10 and lab.friction.max_value==0.90,"friction range")
	for i in [0,1,2]:
		lab.soil.item_selected.emit(i)
		var mu=[0.70,0.30,0.15][i]
		lab.search.open()
		check(lab.chart.key[4]==mu and lab.search.opt.mu==mu,"friction across panels")
		check(lab.soil.text==["Сухо","Мокро","Грязь"][i] and is_equal_approx(lab.friction.value,mu),"weather label and slider")
		check(lab.friction_label.text=="μ "+("%.2f"%mu).replace(".",","),"friction label")
		check(lab.result.state==lab.chart.sample(24,90).state,"editor and map")
		lab.search.close()
	for mu in [0.10,0.15,0.30,0.50,0.70,0.90]:
		lab.friction.value=mu
		check(lab.soil.text=="Своё" and is_equal_approx(lab.chart.key[4],mu),"custom friction")
		var angle=rad_to_deg(atan(mu))
		check(lab.chart.sample(angle-0.05,135).state=="ok","below threshold %.2f"%mu)
		check(lab.chart.sample(angle+0.05,135).state=="slip","above threshold %.2f"%mu)
	lab.friction.value=0.50
	check(lab.result.state=="ok" and lab.weather.rolling==Params.MUD.rolling,"manual grip on mud")
	lab.search.open()
	check(is_equal_approx(lab.search.opt.mu,0.50),"custom search")
	lab.search.close()
	var custom=lab.parameters()
	lab.show_mode.start()
	lab.show_mode.stop()
	check(lab.parameters()==custom and lab.soil.text=="Своё","restore custom after F5")
	lab.choose_weather(1)
	check(lab.result.state=="slip" and is_equal_approx(lab.friction.value,0.30),"preset reset")
	lab.pick(8,90)
	for i in 4:
		lab.tabs[i].pressed.emit()
		check(lab.mode==i and lab.pose.issue=="","mode")
		lab.sliders[0].value=16
		lab.sliders[1].value=90
		check(abs(lab.pose.knee_angle(0)-lab.pose.knee_angle(1))>1.0,"cross slope")
		lab.sliders[1].value=0
		check(abs(lab.pose.knee_angle(0)-lab.pose.knee_angle(1))<0.01,"symmetry")
		await process_frame
	lab.select(2)
	lab.pick(24,0)
	check(lab.result.state=="invalid" and lab.reason.text.contains("Голеностоп"),"front ankle rejection")
	lab.pick(24,180)
	var effort=INF
	for percent in [0,50,100]:
		lab.hook.value=percent
		var cell=lab.chart.sample(24,180)
		check(cell.state=="ok" and lab.result.state=="ok" and abs(cell.effort-lab.result.effort)<0.001,"rock map")
		check(cell.effort<=effort+0.001,"hook monotonicity")
		effort=cell.effort
		lab.search.open()
		check(lab.search.opt.hook_n==percent*3.5,"hook in search")
		lab.search.close()
	lab.show_mode.start()
	check(lab.hook_force()==0,"independent show conditions")
	lab.show_mode.stop()
	check(lab.hook.value==100,"restore hook")
	lab.hook.value=0
	lab.select(3)
	lab.pick(16,0)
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
	while lab.chart.active: lab.chart._process(0)
	check(lab.chart.curve[8].state=="ok" and lab.chart.data[19*25+6].state=="ok","map before cap change")
	lab.cap.value=100
	check(lab.chart.curve[8].state=="limit" and lab.chart.data[19*25+6].state=="limit","cached map after cap change")
	check(lab.info[0].text=="Выше лимита","limit")
	var overload=preload("res://series.gd").new(lab.cap.value).measure(3,[90,45,5,0],8,lab.weather,true)
	check(lab.result.state=="limit" and overload.state==lab.result.state and lab.chart.sample(8,90).state=="limit","same hand limit")
	check(absf(lab.result.effort-overload.hands)<0.001 and lab.result.knees.size()==2,"overload keeps effort and moments")
	lab.search.open()
	check(not search_trial(lab.search.opt,3,[90,45,5,0]).holds,"search excludes overload")
	check(lab.search.score_text(lab.search.opt.baseline[3])=="—","no score above hand limit")
	lab.search.close()
	lab.select(0)
	lab.pick(24,90)
	check(lab.result.state=="slip","wet")
	lab.choose_weather(0)
	check(lab.result.state=="ok","dry")
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=Vector2(119,88)
	lab.chart._gui_input(click)
	check(lab.sliders[0].value==20 and lab.sliders[1].value==90,"chart click")
	for i in 500:
		if not lab.chart.active: break
		await process_frame
	check(lab.chart.data.size()==600 and lab.chart.curve.size()==46,"map complete")
	for pair in [[10,45],[16,44],[148,0]]:
		click.position=Vector2(352,pair[0])
		check(lab.chart._get_tooltip(click.position).begins_with("Уклон %d°   ·   Разворот 360°"%pair[1]),"map tooltip "+str(pair))
		lab.chart._gui_input(click)
		check(lab.sliders[0].value==pair[1] and lab.sliders[1].value==360,"map edge "+str(pair))
	for angle in [0,31,44,45]:
		click.position=Vector2(34+angle*7.2,240)
		lab.chart._gui_input(click)
		check(lab.sliders[0].value==angle and lab.sliders[1].value==360,"curve click "+str(angle))
	lab.pick(45,90)
	check(lab.pose.issue=="" and lab.result.state=="invalid" and lab.result.reason.contains("Голеностоп"),"steep ankle limit")
	check(lab.pose.normal.dot(lab.camera.position)>0,"camera above uphill foot plane")
	lab.select(2)
	for mode in [2,3]:
		var mesh=lab.mountain.props[mode].mesh
		var bottom=mesh.get_aabb().position.y
		var buried=true
		for vertex in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if is_equal_approx(vertex.y,bottom):
				var r=Vector2(vertex.x,vertex.z).length()
				if vertex.y>lab.mountain.ground(vertex.x,vertex.z)-r: buried=false
		check(buried,"rock base below steepest slope "+str(mode))
	while lab.chart.active: lab.chart._process(0)
	for row in [0,1,6,12,23]:
		for column in range(13,25):
			var angle=mini(45,2*(23-row))
			var direct=lab.chart.sample(angle,column*15)
			var mapped=lab.chart.data[row*25+column]
			check(direct.state==mapped.state and direct.get("reason","")==mapped.get("reason",""),"mirror state "+str([angle,column]))
			if direct.state in ["ok","limit"]:
				check(absf(direct.effort-mapped.get("effort",INF))<0.02,"mirror effort "+str([angle,column]))
	var previous=lab.mountain.diagram.basis
	lab.pick(45,0)
	check(lab.pose.issue!="" and lab.mountain.diagram.basis==previous,"hold terrain with rig")
	lab.pick(20,90)
	lab.select(0)
	var event=InputEventKey.new()
	event.pressed=true
	var before=lab.parameters()
	var camera_transform=lab.camera.global_transform
	for key in [KEY_B,KEY_V]:
		event.keycode=key
		lab._unhandled_input(event)
		check(lab.parameters()==before and lab.ui.visible and lab.camera.current
			and lab.camera.global_transform==camera_transform,"unexpected change after "+OS.get_keycode_string(key))
	event.keycode=KEY_F
	lab._unhandled_input(event)
	check(lab.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"side view")
	event.keycode=KEY_R
	lab._unhandled_input(event)
	check(lab.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"return")
	lab.cap.value=Params.HAND_BASE_N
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
		var start=Time.get_ticks_msec()
		while lab.card.pending and Time.get_ticks_msec()-start<60000: await process_frame
		check(not lab.card.pending and lab.card.reliable.get("last_ok")==opt.best[i].reliable,"same reliable slope after applying")
		check(lab.card.score==opt.best[i].score and lab.card.nominal.get("boundary")==opt.best[i].nominal,"same score and boundary after applying")
		lab.search.open()
		check(lab.search.opt==opt,"preserve")
	lab.search.undo()
	check(lab.parameters()==saved,"undo")
	lab.search.open()
	lab.search.lock_angle.button_pressed=true
	while lab.search.running: await process_frame
	for r in lab.search.opt.best: check(r.v[0]==90,"heading")
	lab.search.close()
	await check_card(lab)
	print("Controls: ",errors," errors")
	quit(1 if errors else 0)

func check_card(lab):
	var card=lab.card
	lab.choose_weather(1)
	lab.pick(8,0)
	lab.apply_pose(1,[0,40,28,0],true)
	check(not lab.rock.visible and card.pending,"tree starts assessment")
	var start=Time.get_ticks_msec()
	while card.pending and Time.get_ticks_msec()-start<30000: await process_frame
	print("Tree assessment ms ",Time.get_ticks_msec()-start)
	check(not card.pending and card.reliable.last_ok==15.8,"400-sample reliable slope")
	check(card.tooltip_text.contains("362/400") and card.tooltip_text.contains("95%"),"uncertainty at last success")
	check(card.reserve_text()=="+7,8°","reserve relative to reliable slope")
	lab.pick(16,0)
	check(not card.pending and card.reserve_text()=="−0,2°","negative reserve without recomputation")
	lab.sliders[3].value=46
	await process_frame
	lab.sliders[4].value=-8
	check(card.pending and card.reliable.is_empty() and card.tooltip_text=="","discard old reliability")
	start=Time.get_ticks_msec()
	while card.pending and Time.get_ticks_msec()-start<30000: await process_frame
	check(not card.pending and card.reliable.last_ok==null and card.reserve_text()=="—","no range from zero")
	lab.pick(8,90)
	lab.select(3)
	lab.cap.value=100
	check(lab.rock.visible and card.score==null and card.reserve_text()=="—","no score or reserve on overload")
	lab.select(0)
	check(not lab.rock.visible,"hook hidden without rock")
