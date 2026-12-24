extends SceneTree
const Pose=preload("res://pose.gd")
const Balance=preload("res://balance.gd")
func _init():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	call_deferred("run",lab)

func run(lab):
	var p=Pose.new(1,24,0,40,46,-8,0)
	var m=Pose.new(1,24,0,40,46,-8,1)
	var w=Pose.new(1,24,0,40,46,-8,2)
	assert(w.limbs[1][0].z>m.limbs[1][0].z and w.limbs[1][4].z<m.limbs[1][4].z)
	assert(w.chest.y<m.chest.y)
	var series=preload("res://series.gd").new(350)
	var baseline=Balance.solve(p,1,0.3)
	for model in [m,w]:
		var r=Balance.solve(model,1,0.3)
		print(model.kg," kg ",r.state," ",r.get("effort"))
		assert(r.state=="ok" and r.residual<0.1)
		if model==m: assert(absf(r.effort-baseline.effort*m.kg/p.kg)<0.001)
		series.body=model.body
		series.cap=350
		assert(series.measure(1,[0,40,46,-8],24,1,true).state=="ok")
		series.cap=10
		assert(series.measure(1,[0,40,46,-8],24,1,true).state=="limit")
		lab.cycle_body()
		assert(lab.pose.kg==model.kg and lab.chart.key[6]==model.body)
		lab.search.open()
		assert(is_equal_approx(lab.search.opt.cap,350*Pose.ARM[model.body]))
		lab.search.close()
	print("Anthropometry OK")
	quit()
