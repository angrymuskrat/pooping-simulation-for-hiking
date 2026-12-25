extends SceneTree
const Pose=preload("res://pose.gd")
const Params=preload("res://parameters.gd")
const Evaluation=preload("res://evaluation.gd")
const R=preload("res://reliability.gd")
var errors=0

func check(ok,message):
	if not ok:
		errors+=1
		printerr(message)

func report_point(label,angle,stats):
	if stats==null: return
	print(("%s  %.1f°  %d/%d  %.2f%%  [%.2f%%, %.2f%%]"%[label,angle,stats.successes,stats.total,
		stats.rate*100,stats.low*100,stats.high*100]).replace(".",","))

func check_contacts():
	var rng=RandomNumberGenerator.new()
	rng.seed=2515
	var counts=[0,0,0]
	for i in 2000:
		var mode=1+i%3
		var v=Pose.PRESETS[mode]
		var p=Pose.new(mode,rng.randf_range(0,45),rng.randf_range(0,360),v[0]+rng.randf_range(-6,6),v[1]+rng.randf_range(-8,8),rng.randf_range(-8,8),i/3%3)
		if not p.rejection(40).is_empty(): continue
		var m=Evaluation.new(rng.randf_range(0.10,0.5),true,Params.hand_limit(350,p.body),0.5,175*(i/9%3))
		var decision=R.Contact.check(p,m)
		counts[decision+1]+=1
		if decision!=0:
			var r=m.evaluate(p)
			check(r.state!="error" and r.holds==(decision==1),"contact certificate "+str([i,p.settings,decision,r.state]))
	check(counts.min()>0,"all contact decisions exercised")
	print("Contact checks ",counts)
	var sample=R.new(R.SELECTION)
	var cache={}
	var rock=Pose.new(3,0,45,40,10,0)
	for hook in [0,175,350,0]:
		var m=Evaluation.new(0.15,true,350,0.5,hook)
		var exact=sample.assess(rock,m)
		check(sample.assess(rock,m,cache)==exact,"hook cache "+str(hook))
		var quick=sample.competition_range(rock,m)
		check(quick.last_ok==exact.last_ok and quick.last_success==exact.last_success,"competition threshold "+str(hook))
	var free=Pose.new(0,0,180,60,28,8)
	var wet=Evaluation.new(0.3,false,350)
	var top=sample.assess(free,wet).last_ok
	check(sample.candidate(free,wet,null,top+0.5).last_ok==top,"keep the last eligible tenth")
	check(sample.candidate(free,wet,null,top+2.0).last_ok==null,"skip unreachable tie")
	var zero=Evaluation.new(0.15,true,0)
	check(sample.assess(rock,zero,cache)==sample.assess(rock,zero),"cache cannot transfer to zero limit")

func _init():
	check_contacts()
	var selection=R.new(R.SELECTION)
	var final=R.new(R.FINAL)
	check(selection.offsets.size()==100 and final.offsets.size()==400,"sample sizes")
	check(selection.offsets==R.new(R.SELECTION).offsets and final.offsets==R.new(R.FINAL).offsets,"reproducible offsets")
	check(selection.offsets!=final.offsets.slice(0,100),"independent samples")
	var threshold=R.summary(90,100)
	check(threshold.holds and not R.summary(89,100).holds,"inclusive threshold")
	check(absf(threshold.low-0.825634)<0.00001 and absf(threshold.high-0.944771)<0.00001,"Wilson 90/100")
	check(R.summary(0,100).high>0 and R.summary(100,100).low<1,"nonzero uncertainty at endpoints")
	var p=Pose.new(0,0,135,48,32)
	var wet=Evaluation.new(0.30,false,350)
	var bad=selection.assess(p,Evaluation.new(NAN,true,350))
	check(bad.cause=="error" and bad.boundary==null and bad.first_failure==null,"solver error")
	var unreachable=selection.assess(Pose.new(3,0,0,68,55),wet)
	check(unreachable.boundary==null and unreachable.failed_at==0 and unreachable.first_failure!=null and unreachable.first_failure.total==100,"no range")
	var flat=selection.assess(p,Evaluation.new(0.0,false,350))
	check(flat.last_ok==0 and flat.last_success!=null and flat.last_success.holds,"flat only "+str(flat))
	var dry=selection.at_slope(p,Evaluation.new(0.70,false,350),20)
	var slippery=selection.at_slope(p,wet,20)
	check(dry.holds and not slippery.holds and dry==selection.at_slope(p,Evaluation.new(0.70,false,350),20),"weather and repeat")
	check(selection.at_slope(Pose.new(0,0,495,48,32),wet,20)==slippery,"wrapped yaw")
	var old=Pose.new(1,0,0,40,46,-8)
	var candidate=Pose.new(1,0,0,40,28,0)
	var report="--report" in OS.get_cmdline_user_args()
	for weather in (Params.WEATHER if report else [Params.WET]):
		var model=Evaluation.new(weather.mu,true,350,weather.palm)
		for batch in [selection,final]:
			var a=batch.assess(old,model)
			var b=batch.assess(candidate,model)
			print(weather.name," · ",batch.offsets.size()," проб · доля и 95%-й интервал Уилсона")
			for pair in [[old,a],[candidate,b]]:
				var v=pair[0].settings
				var result=pair[1]
				print("  Таз %d см, наклон %d°, сдвиг %d см"%[v[1],v[2],v[3]])
				report_point("    Порог пройден",result.last_ok,result.last_success)
				report_point("    Ниже порога",result.failed_at,result.first_failure)
			check(a.cause!="error" and b.cause!="error","solver "+weather.name)
			if batch==final:
				check(b.last_ok!=null and (a.last_ok==null or a.last_ok<b.last_ok),"ranking "+weather.name)
			if weather==Params.WET and batch==final:
				check(b==R.new(R.FINAL).assess(candidate,model),"repeat final assessment")
	print("Reliability failures: ",errors)
	quit(1 if errors else 0)
