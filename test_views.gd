extends SceneTree

func _init():
	call_deferred("run")

func press(lab,key):
	var event=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	lab._unhandled_input(event)

func snap(name):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/"+name+".png"))

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	lab.pick(28,90)
	press(lab,KEY_F)
	await snap("profile")
	press(lab,KEY_R)
	press(lab,KEY_H)
	lab.pick(8,90)
	await snap("forest")
	lab.select(3)
	await snap("stone")
	lab.select(1)
	lab.orbit=3.5
	lab.update_camera()
	await snap("other")
	var start=Time.get_ticks_usec()
	for i in 120:
		lab.orbit=TAU*i/120
		lab.update_camera()
		await RenderingServer.frame_post_draw
	print("120 frames, average FPS: ",120000000.0/(Time.get_ticks_usec()-start))
	quit()
