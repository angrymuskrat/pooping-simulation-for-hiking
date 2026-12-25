extends SceneTree
const Params=preload("res://parameters.gd")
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
	var series=preload("res://series.gd").new(Params.HAND_BASE_N)
	series.hook_n=Params.HOOK_MAX_N
	var rock=series.measure(2,[180,60,46,0],24,Params.WET,true)
	assert(rock.state=="ok" and rock.hands>0)
	series.cap=rock.hands
	assert(series.measure(2,[180,60,46,0],24,Params.WET,true).state=="ok")
	series.cap=rock.hands-0.01
	assert(series.measure(2,[180,60,46,0],24,Params.WET,true).state=="limit")
	series.cap=Params.HAND_BASE_N
	var baseline=Balance.solve(p,1,Params.WET.mu)
	for model in [m,w]:
		var r=Balance.solve(model,1,Params.WET.mu)
		print(model.kg," kg ",r.state," ",r.get("effort"))
		assert(r.state=="ok" and r.residual<0.1)
		if model==m: assert(absf(r.effort-baseline.effort*m.kg/p.kg)<0.001)
		series.body=model.body
		assert(series.measure(1,[0,40,46,-8],24,Params.WET,true).state=="ok")
		series.cap=Params.HAND_MIN_N
		assert(series.measure(1,[0,40,46,-8],24,Params.WET,true).state=="limit")
		series.cap=Params.HAND_BASE_N
		lab.cycle_body()
		assert(lab.pose.kg==model.kg and lab.chart.key[6]==model.body)
		lab.search.open()
		assert(is_equal_approx(lab.search.opt.cap,series.limit(model.body)))
		lab.search.close()
	print("Anthropometry OK")
	quit()
