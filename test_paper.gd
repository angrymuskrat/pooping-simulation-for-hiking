extends SceneTree
const Model=preload("res://paper_model.gd")
var errors=0

func check(ok,msg):
	if not ok:
		errors+=1
		printerr(msg)

func _init():
	call_deferred("run")

func run():
	var m=Model.new()
	check(is_equal_approx(m.limit(),8.0) and is_equal_approx(m.deflection(),12.0),"reference")
	m.set_wet=1.0
	for i in 50: m.step(0.033)
	check(m.torn and is_equal_approx(m.load_n,6.0) and is_equal_approx(m.wet,0.6),"tear by water")
	for mat in 3:
		for n in range(1,7):
			var last=INF
			for i in 11:
				m=Model.new()
				m.sample=mat
				m.count=n
				m.set_wet=i/10.0
				m.fresh()
				var limit=m.limit()
				check(last>limit,"declining strength")
				last=limit
				if n>1: check(limit>Model.strength(mat,n-1,m.wet),"sheet count")
				m.press()
				for step in 150: m.step(0.04)
				check(m.torn and not m.running and m.opening==1 and is_equal_approx(m.load_n,limit),"ramp")
				var pick=Model.lightest(limit,m.wet)
				if not pick.is_empty():
					check(Model.strength(pick.material,pick.count,m.wet)>limit,"survives")
				for j in 3:
					for k in range(1,7):
						if Model.strength(j,k,m.wet)>limit:
							check(not pick.is_empty() and Model.SAMPLES[j][4]*k>=pick.mass,"lightest")
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	lab.select(3)
	var before=lab.parameters()
	lab.switch_lab(true)
	var paper=lab.paper_lab
	check(paper.bench.camera.current and not lab.ui.visible,"lab view")
	paper.toggle_section()
	check(paper.bench.cover.visible,"full ring")
	paper.sliders[1].value=80
	paper._process(0.05)
	check(paper.m.wet>0.4,"wetting")
	paper.fresh()
	paper.select_material(1)
	paper.sliders[0].value=4
	paper.press()
	paper._process(0.05)
	var f=paper.m.load_n
	paper.press()
	paper._process(0.05)
	check(f>0 and paper.m.load_n==f,"pause")
	paper.press()
	lab.switch_lab(false)
	await process_frame
	check(lab.camera.current and lab.parameters()==before and paper.m.load_n==f,"slope restored")
	lab.switch_lab(true)
	for i in 130: paper._process(0.05)
	check(paper.m.torn and not paper.sliders[2].editable,"broken state")
	paper.press()
	check(not paper.m.torn and paper.sliders[2].editable and paper.m.load_n==0,"reset")
	print("198 trials and lab controls. Failures: ",errors)
	quit(1 if errors else 0)
