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
	key(p,KEY_SPACE)
	p._process(2)
	check(p.time==0,"pause")
	key(p,KEY_RIGHT)
	check(p.cue==1 and p.paused,"step")
	key(p,KEY_HOME)
	key(p,KEY_SPACE)
	while not p.series.done: p.series.tick()
	check(p.series.errors==0 and p.series.checks==p.series.total,"series")
	for second in 360:
		p._process(1.0)
		check(p.cue==mini(17,(second+1)/20),"automatic timeline")
		if second==320 or second==323: await process_frame
	check(p.time==360,"auto finish")
	for i in 18:
		p.seek(i*20+16)
		await process_frame
		check(p.cue==i,"cue")
		if i<9 or i==17:
			print(i," ",lab.info[0].text," ",lab.info[1].text)
			check(lab.pose.issue=="","pose")
		if i in [9,10,11]:
			check(p.paper.torn==(i==10),"tear")
		if "--preview" in OS.get_cmdline_user_args() and i in [0,6,8,10,13,15,16,17]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../build/show%d.png"%i)
	p.seek(360)
	check(p.time==360,"end")
	key(p,KEY_SPACE)
	check(p.time==0,"repeat")
	p.seek(216)
	key(p,KEY_ESCAPE)
	check(not p.visible and lab.parameters()==before and lab.camera.current and lab.ui.visible,"restore")
	print("presentation failures ",failures)
	quit(failures)
