extends SceneTree
const Series=preload("res://series.gd")
var errors=0

func check(ok,msg):
	if not ok:
		errors+=1
		printerr(msg)

func _init():
	call_deferred("run")

func run():
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var start=lab.parameters()
	var panel=lab.ranking
	panel.open()
	panel.toggle()
	await process_frame
	check(panel.run.checks==0,"pause")
	panel.toggle()
	while not panel.run.done:
		panel.run.tick(500000)
		await process_frame
	panel.sync()
	var s=panel.run
	check(s.errors==0 and s.checks==s.total,"complete series")
	check(s.sites.size()==3 and s.poses.size()==4 and s.rows.size()==20,"all groups")
	var rock=s.poses[1]
	var open=s.poses[2]
	check(rock.mode==2 and open.mode==0 and rock.successes==open.successes and rock.gap>open.gap and rock.privacy>open.privacy and rock.quality>open.quality,"privacy tie break")
	check(Series.quality(0,350,0,100,100)==100 and Series.quality(350,350,90,0,0)==0,"quality bounds")
	check(s.save_csv("res://../build/series.csv"),"export trials")
	check(s.save_summary("res://../build/ranking.csv"),"export summary")
	check(s.save_summary("res://../build/men.csv",1) and s.save_summary("res://../build/women.csv",2),"profile exports")
	print("Completed checks ",s.checks)
	var original=s.poses[0].quality
	for profile in [1,2,3,0]:
		panel.cycle_profile()
		check(s.profile==profile and s.poses.size()==4 and s.sites.size()==3,"profile")
		for row in s.rows:
			var risks=row.risks
			check(row.jet==[(risks[2]+risks[3])/2,risks[2],risks[3],0.0][profile],"jet scoring")
			check(row.quality<=1000 and row.quality>=-1,"score bounds")
		check(s.rows==s.rankings[profile].rows,"profile book")
	check(s.poses[0].quality==original,"restore profile")
	var second=Series.new(350)
	while not second.tick(30000): pass
	print("Repeat complete ",second.checks)
	check(second.rankings==s.rankings,"repeatability")
	for i in 20:
		var r=s.rows[i]
		var counts=[0,0]
		for k in 32:
			var trial=r.stages[2].trials[k]
			if trial.state=="ok":
				counts[k/16]+=1
				check(trial.hands<=s.cap,"overload")
			if r.mode==0: check(trial==r.stages[1].trials[k],"unassisted control")
		check(counts==r.stages[2].counts and counts.min()==r.worst,"score")
		if i>0: check(s.rows[i-1].key>=r.key,"order")
	panel.switch_tab(2)
	for page in 4:
		if page: panel.turn(1)
		for j in 3:
			panel.stage=j
			panel.ground=1
			panel.idx=12
			panel.sync()
			var expected=s.rows[page*5].stages[j].trials[28]
			if expected.state=="invalid": continue
			panel.replay()
			var state=lab.result.state
			if state=="ok" and lab.result.effort>s.cap: state="limit"
			check(state==expected.state and lab.sliders[0].value==24,"replay")
			if state=="ok": check(abs(lab.result.effort-expected.hands)<0.001,"replay load")
			panel.open()
	panel.restore()
	check(lab.parameters()==start,"restore")
	panel.open()
	panel.cap.value=10
	panel.toggle()
	while not panel.run.done:
		panel.run.tick(500000)
		await process_frame
	panel.sync()
	check(panel.run.cap==10 and panel.run.checks==22560,"complete low cap")
	for i in [1,2]:
		check(panel.run.save_summary("res://../build/low-%d.csv"%i,i),"low export")
	check(panel.run.errors==0 and panel.run.rows[0].worst<s.rows[0].worst,"cap sensitivity")
	print("350 N: ",s.sites[0].worst," / 16; 10 N: ",panel.run.rows[0].worst," / 16. Failures: ",errors)
	quit(1 if errors else 0)
