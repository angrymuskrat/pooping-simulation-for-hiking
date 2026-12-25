extends SceneTree
const Params=preload("res://parameters.gd")
const Opt=preload("res://optimizer.gd")
const Score=preload("res://score.gd")
const Series=preload("res://series.gd")
var errors=0

func check_result(ok,message):
	if not ok:
		errors+=1
		printerr(message)

func test_points():
	var r={"state":"ok","knee":0.0,"hip":0.0,"elbow":0.0,"hands":0.0,"cargo":0,"roll":0,"male":0,"female":0}
	check_result(Score.points(r,0,0)==100.0,"unloaded, zero cap")
	var scales={"knee":100,"hip":100,"elbow":40,"hands":350}
	for part in scales:
		var scale=scales[part]
		for step in 11:
			r[part]=scale*step/10.0
			check_result(is_equal_approx(Score.points(r,0,350),100.0-7*step),part+" monotonic")
		r[part]=0.0
	r.knee=150
	r.hip=200
	check_result(Score.points(r,0,350)==30.0,"peak saturates")
	r.cargo=9
	r.roll=9
	r.male=9
	r.female=9
	check_result(Score.points(r,0,350)==0.0,"no reserve, all hits")
	r.knee=0
	r.hip=0
	r.male=0
	r.female=0
	r.roll=0
	check_result(Score.points(r,0,350)==85.0,"cargo weight")
	r.cargo=0
	r.roll=9
	check_result(Score.points(r,0,350)==92.5,"roll weight")
	r.male=9
	r.knee=33
	r.roll=0
	check_result(is_equal_approx(Score.points(r,2,182),65.0),"scaled leg")
	r.knee=0
	r.elbow=10.4
	r.hands=91
	check_result(is_equal_approx(Score.points(r,2,182),65.0),"peak of scaled arm and hand")
	r.elbow=0
	r.hands=0
	for profile in 4:
		check_result(Score.points(r,profile,350)==[96.25,92.5,100.0,100.0][profile],"jet profile")
	for state in ["invalid","edge","slip","both","error","limit"]:
		check_result(Score.points({"state":state},0,350)==null,state+" has no score")

func test_winner():
	var lead={"reliable":16.0,"score":15.0}
	var tie={"reliable":15.5,"score":25.0}
	var outside={"reliable":15.4,"score":100.0}
	for group in [[lead,tie,outside],[outside,tie,lead],[tie,lead,outside]]:
		check_result(Opt.winner(group)==tie,"compare with maximum, inclusive half degree")
	lead.reliable=16.1
	tie.reliable=15.6
	check_result(Opt.winner([lead,tie])==tie,"fractional half degree")
	var same={"reliable":16.0,"score":25.0}
	check_result(is_same(Opt.winner([tie,same]),tie),"retain original when tied")
	var none={"reliable":null,"score":100.0}
	var flat={"reliable":0.0,"score":0.0}
	var invalid={"reliable":null,"score":null}
	check_result(Opt.winner([none,flat])==flat,"flat only beats missing range")
	check_result(Opt.winner([invalid,none])==none,"valid pose without continuous range")
	check_result(Opt.winner([invalid])==null,"no eligible pose")

func test_common_scores():
	var series=Series.new(350)
	var a=series.run_set(0,[180,60,28,8],[0,20],false)
	var b=series.run_set(3,[180,40,10,8],[0,20],true)
	var common=Series.common_indices([a,b])
	check_result(common==[0,1,2],"exclude wet 20 degrees for the whole group")
	check_result(series.mean_score(a,[],0)==null,"no common trials, no tie breaker")
	var first=series.mean_score(a,common,0)
	var second=series.mean_score(b,common,0)
	check_result(first!=second,"distinct tie breakers")
	var expected=a.v if first>second else b.v
	check_result(series.choose_training([a,b])==expected and series.choose_training([b,a])==expected,"common score independent of order")

func _init():
	test_points()
	test_winner()
	test_common_scores()
	for setup in [[45,0.3,350,true,true],[8,0.3,350,true,false],[25,0.3,350,true,false],[10,0.7,100,true,true],[15,0.7,350,false,false],[25,0.3,10,true,false]]:
		var start=Time.get_ticks_msec()
		var weather=Params.WET if setup[1]==0.3 else Params.DRY
		var opt=Opt.new(setup[0],weather,setup[2],setup[3],setup[4],1,[90,46,12,0])
		while not opt.tick(): OS.delay_msec(1)
		print(setup," ms=",Time.get_ticks_msec()-start," errors=",opt.numeric_errors," checked=",opt.checked)
		if opt.numeric_errors: errors+=1
		for i in 4:
			var r=opt.best[i]
			print(i," ",r)
			var base=opt.baseline[i]
			if base.score!=null:
				check_result(r.score!=null and Opt.winner([base,r])==r,"never worse than baseline")
			if setup[4] and r.v[0]!=90: errors+=1
			if r.score==null:
				if setup[0]==8 or (setup[0]==25 and setup[2]==350 and i!=0): errors+=1
				continue
			if setup[0]==25 and i==0: errors+=1
			if setup[0]==25 and setup[2]==10: errors+=1
			if r.hands>setup[2] or (not setup[3] and r.hands>0): errors+=1
			var trial=Series.new(setup[2]).measure(i,r.v,setup[0],weather,setup[3])
			check_result(Score.points(trial,0,setup[2])==r.score,"series and search agree")
			var check=opt.evaluate(i,r.v)
			check_result(abs(check.score-r.score)<=1e-6,"repeated score")
			check_result(r.samples==400 and r.nominal==check.nominal,"independent final and same boundary")
	print("Failures: ",errors)
	quit(1 if errors else 0)
