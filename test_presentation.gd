extends SceneTree
var failures=0
func check(condition,msg):
	if not condition:
		failures+=1
		printerr(msg)

func _init():
	call_deferred("run")

func key(p,k):
	var event=InputEventKey.new()
	event.keycode=k
	event.pressed=true
	p._input(event)

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var before=lab.parameters()
	var p=lab.show_mode
	key(p,KEY_F5)
	check(p.visible,"start")
	check(p.CUES.size()==14 and p.END==280,"scenes")
	if failures:
		quit(1)
		return
	key(p,KEY_SPACE)
	p._process(2)
	check(p.time==0,"pause")
	key(p,KEY_RIGHT)
	check(p.cue==1 and p.paused,"step")
	key(p,KEY_HOME)
	key(p,KEY_SPACE)
	while not p.series.done: p.series.tick()
	check(p.series.errors==0 and p.series.checks==p.series.total,"series")
	for second in int(p.END):
		p._process(1.0)
		check(p.cue==mini(p.FINALE,int((second+1)/p.BEAT)),"automatic timeline")
		if second in [p.WINNER*p.BEAT,p.WINNER*p.BEAT+3]: await process_frame
	check(p.time==p.END,"auto finish")
	for i in p.CUES.size():
		p.seek(i*p.BEAT+16)
		await process_frame
		check(p.cue==i,"cue")
		if i<9 or i==p.FINALE:
			print(i," ",lab.info[0].text," ",lab.info[1].text)
			check(lab.pose.issue=="","pose")
		if "--preview" in OS.get_cmdline_user_args() and i in [0,6,8,p.GRID,p.REVEAL,p.WINNER,p.FINALE]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../build/show%d.png"%i)
	key(p,KEY_END)
	check(p.cue==p.REVEAL,"awards")
	var winners=[]
	for i in 4:
		var winner=p.series.poses[i].key==p.series.poses[0].key
		if winner: winners.append(p.series.poses[i].mode)
		check(p.revealed(i,0)==(not winner),"shared places")
	check(not winners.is_empty() and winners.size()<4,"winner and lower ranks")
	p.seek(p.WINNER*p.BEAT)
	for i in 4:
		check(p.revealed(i,2.99)==(p.series.poses[i].mode not in winners) and p.revealed(i,3) and p.revealed(i,5),"winner reveal")
	p.seek(p.END+50)
	check(p.time==p.END,"end")
	key(p,KEY_SPACE)
	check(p.time==0,"repeat")
	p.seek(116)
	key(p,KEY_ESCAPE)
	check(not p.visible and lab.parameters()==before and lab.camera.current and lab.ui.visible,"restore")
	print("presentation failures ",failures)
	quit(failures)
