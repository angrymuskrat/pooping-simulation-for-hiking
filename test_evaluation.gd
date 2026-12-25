extends SceneTree
const P=preload("res://pose.gd")
const B=preload("res://balance.gd")
const Params=preload("res://parameters.gd")
const E=preload("res://evaluation.gd")
var errors=0

func check(ok,message):
	if not ok:
		errors+=1
		printerr(message)

func _init():
	var wet=E.new(0.30,false,350)
	var slope=wet.evaluate(P.new(0,17,135,48,32),true)
	check(not slope.holds and slope.cause=="slip","current slip")
	check(slope.range.last_ok==16.6 and slope.range.boundary==16.7 and slope.range.cause=="slip","wet threshold")
	var rock=E.new(0.7,true,350,0.5,350,50)
	var island=rock.evaluate(P.new(2,16,135,46,28),true)
	check(island.holds and island.range.last_ok==null and island.range.boundary==null and island.range.failed_at==0,"cannot start at zero")
	var ceiling=rock.evaluate(P.new(3,10,0,40,10),true)
	check(ceiling.range.last_ok==45 and ceiling.range.failed_at==null and ceiling.range.cause=="","ceiling "+str(ceiling.range))
	var rear=P.new(3,8,90,45,5)
	var load=E.new(0.3,true,350).evaluate(rear)
	check(load.holds and load.effort>0 and load.knees.size()==2 and load.elbows.size()==2 and load.hips.size()==2,"moments")
	check(E.new(0.3,true,load.effort).evaluate(rear).holds,"equal cap")
	var shortfall=E.new(0.3,true,0).evaluate(rear,true)
	check(not shortfall.holds and shortfall.cause=="limit" and shortfall.effort==load.effort and shortfall.range.cause=="limit","zero cap")
	check(wet.evaluate(P.new(1,30,0,40,46,-8)).cause=="ankle","ankle")
	check(wet.evaluate(P.new(3,0,0,68,55)).cause=="geometry","geometry")
	var bad=E.new(NAN,true,350).evaluate(rear,true)
	check(bad.state=="error" and bad.range.cause=="error" and bad.range.boundary==null,"solver error")
	for a in [16.8,17.0]:
		var supported=E.new(0.3,true,587,0.5,350,42).evaluate(P.new(3,a,177,40,26))
		check(supported.holds,"rear contact "+str(a))
	check(E.new(0.3,true,608,0.5,175,36).evaluate(P.new(3,17.8,198,43,43,-7,1)).holds,"male rear contact")
	compare_support()
	compare_grid()
	print("Evaluation failures: ",errors)
	quit(1 if errors else 0)

func compare_grid():
	var rng=RandomNumberGenerator.new()
	rng.seed=2510
	var started=0
	for i in 100:
		var mode=i%4
		var body=rng.randi_range(0,2)
		var yaw=rng.randi_range(0,359)
		var h=rng.randi_range(40,60)
		var lean=rng.randi_range(5,46)
		var shift=rng.randi_range(-8,8)
		var weather=Params.WEATHER[rng.randi_range(0,2)]
		var hook=Params.HOOK_FRACTIONS[rng.randi_range(0,2)]*Params.HOOK_MAX_N
		var hands=i%5!=0
		var cap=Params.hand_limit(rng.randi_range(10,750),body)
		var ankle=rng.randi_range(30,50)
		var model=E.new(weather.mu,hands,cap,weather.palm,hook,ankle)
		var actual=model.evaluate(P.new(mode,16,yaw,h,lean,shift,body),true).range
		var last=null
		var cause=""
		for tick in range(451):
			var p=P.new(mode,tick/10.0,yaw,h,lean,shift,body)
			var r=B.solve(p,mode,weather.mu,hands,B.FRICTION_RAYS,weather.palm,hook,ankle)
			if r.state!="ok" or r.effort>cap:
				cause="limit" if r.state=="ok" else r.state
				if cause=="invalid": cause="ankle" if r.reason.contains("Голеностоп") else "geometry"
				break
			last=tick/10.0
		if last!=null: started+=1
		var expected=last
		if last!=null and last<45:
			var middle=P.new(mode,last+0.05,yaw,h,lean,shift,body)
			var mid=B.solve(middle,mode,weather.mu,hands,B.FRICTION_RAYS,weather.palm,hook,ankle)
			check(mid.state!="error","midpoint "+str(i))
			if mid.state=="ok" and mid.effort<=cap: expected=snappedf(last+0.1,0.1)
		check((actual.boundary==null and expected==null) or (actual.boundary!=null and expected!=null and is_equal_approx(actual.boundary,expected)),"boundary "+str(i))
		check(cause!="error" and actual.last_ok==last and actual.cause==cause,"grid "+str([i,last,cause,actual]))
	check(started>0 and started<100,"mixed outcomes")
	print("100 grid comparisons, stable at zero: ",started)

func compare_support():
	var counts=[0,0,0,0]
	var rng=RandomNumberGenerator.new()
	rng.seed=2513
	for i in 800:
		var mode=i%4
		var body=i%3
		var v=P.PRESETS[mode]
		var p=P.new(mode,rng.randf_range(0,35),rng.randf_range(0,360),v[0]+rng.randf_range(-4,4),
			v[1]+rng.randf_range(-6,6),rng.randf_range(-8,8),body)
		var model=E.new(rng.randf_range(0.15,0.7),true,Params.hand_limit(350,body),Params.PALM_MU,i%5*60)
		if model.certifies_support(p):
			counts[mode]+=1
			check(model.evaluate(p).holds,"support witness "+str([mode,p.settings,body]))
	print("Support witnesses ",counts)
	check(counts[0]==0 and counts.slice(1).min()>0,"all support types verified")
