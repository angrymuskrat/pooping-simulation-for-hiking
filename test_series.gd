extends SceneTree
const Params=preload("res://parameters.gd")
const Series=preload("res://series.gd")
const C=preload("res://competition.gd")
var errors=0

# Replay the historical tie choice only if it still leads on both success counts.
class GoldenSeries extends "res://series.gd":
	var expected
	func choose_training(group):
		var target=expected[str(body)][current].v
		for candidate in group:
			if candidate.v.map(func(v): return float(v))==target: return candidate.v
		return super.choose_training(group)


func check_legacy():
	var s=Series.new(Params.HAND_BASE_N)
	while not s.tick(500000): await process_frame
	check(s.errors==0 and s.checks==22560,"legacy series")
	for row in s.poses:
		check(row.stages[2].counts==[[16,9],[15,15],[16,13],[16,16]][row.mode],"ankle-limited scores %d"%row.mode)
	check(s.poses[0].mode==3,"rear support wins at 40 degrees")
	var unrestricted=Series.new(Params.HAND_BASE_N,Params.WET,0.0,180)
	while not unrestricted.tick(500000): await process_frame
	for i in 4:
		if unrestricted.poses[i].mode>=2:
			check(unrestricted.poses[i].stages[2].counts==[16,16],"rock without ankle limit")
			var leader=unrestricted.poses[0]
			var rock=unrestricted.poses[i]
			check(leader.score>=rock.score and (Series.place(unrestricted.poses,i)==1)==(leader.score==rock.score),"rock tie resolved by points")
	var legacy=GoldenSeries.new(Params.HAND_BASE_N,Params.WET,0.0,180)
	legacy.friction_rays=8
	for i in legacy.grounds.size():
		legacy.grounds[i]=legacy.grounds[i].duplicate()
		legacy.grounds[i].palm=0.0
	var golden=JSON.parse_string(FileAccess.get_file_as_string("res://../golden/rating.json"))
	check(golden is Dictionary and golden.has_all(["0","1","2"]),"rating baseline")
	if golden is Dictionary:
		legacy.expected=golden
		while not legacy.tick(500000): await process_frame
		for body in golden:
			var rows=legacy.books[int(body)]
			check(rows.size()==20 and golden[body].size()==20,"rating size")
			var by_id=rows.duplicate()
			by_id.sort_custom(func(a,b): return a.id<b.id)
			for i in mini(rows.size(),golden[body].size()):
				var expected=golden[body][i]
				var row=by_id[i]
				check(row.id==i and row.id==expected.id and row.v.map(func(v): return float(v))==expected.v
					and row.stages[2].counts.map(func(v): return float(v))==expected.counts,
					"rating body %s id %d"%[body,i])
	for i in range(1,legacy.poses.size()):
		check(Series.primary(legacy.poses[i])==Series.primary(legacy.poses[1]),"shared second on historical counts")

	for profile in [1,2]:
		var leader=s.rankings[profile].poses[0]
		check(leader.successes==32 and leader.mode==(3 if profile==1 else 1),"legacy winner")
		check(leader.v==([180,40,10,8] if profile==1 else [0,40,28,-8]),"legacy geometry")
		check(leader.effort==(2020 if profile==1 else 654),"legacy load")

func check(ok,msg):
	if not ok:
		errors+=1
		printerr(msg)

func _init():
	call_deferred("run")

func test_groups():
	var rows=[]
	for v in [[16.1,10.0],[15.6,20.0],[15.5,90.0],[null,100.0],[0.0,0.0]]:
		rows.append({"id":rows.size(),"cases":[{"reliable":v[0],"points":[[v[1]],[],[100.0]]}]})
	var group=C.rank(rows,0,0)
	check(group.map(func(x): return x.id)==[1,0,2,4,3],"tie anchored to best, zero before absent")
	check(group[0].score==60 and group[1].score==55 and group[0].common==2,"only shared successful slopes")
	check(group[2].score==null and group[4].place==null,"no isolated tie score or missing place")
	rows[1].cases[0].points=[[],[45.0]]
	group=C.rank(rows,0,0)
	check(group[0].place==group[1].place and group[0].score==null,"no intersection means shared place")

func run():
	test_groups()
	var lab=load("res://main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var panel=lab.ranking
	var start=lab.parameters()
	panel.open()
	var s=panel.run
	check(s.total==360 and s.grounds.size()==3,"360 weather cases")
	check(not s.save_csv("res://../build/incomplete.csv"),"reject incomplete")
	panel.toggle()
	await process_frame
	check(s.checks==0,"pause")
	panel.toggle()
	var begin=Time.get_ticks_msec()
	var last=0
	while not s.done:
		await process_frame
		if s.checks>=last+30:
			last=s.checks
			print("Cases ",last," ms ",Time.get_ticks_msec()-begin)
	var elapsed=Time.get_ticks_msec()-begin
	print("Series ms ",elapsed," errors ",s.errors," checks ",s.checks)
	if s.errors or s.checks!=360:
		quit(1)
		return
	check(s.rankings.size()==4 and s.limit(3)==350,"no stream")
	check(not s.save_csv("res://../build/missing-directory/result.csv"),"report write errors")
	for profile in 4:
		var book=s.rankings[profile]
		check(book.rows.size()==40 and book.poses.size()==8 and book.sites.size()==5,"groups")
		for row in book.rows:
			var worst=45.0
			for g in 3:
				var c=row.cases[g]
				check(c.v[0]==row.yaw and c.g==g and c.body==(0 if profile==3 else profile),"fixed heading and body")
				check(c.hook==[0,0,0,175,350][c.site],"hook")
				if c.reliable==null: worst=null
				else:
					check(c.stats.total==400 and c.stats.successes>=360,"400 independent checks")
					if worst!=null: worst=minf(worst,c.reliable)
			check(row.reliable==worst,"worst weather")
			if row.tech==2 and row.yaw==180: check(row.reliable!=null,"front grid includes robust poses")
		if profile<3:
			var name=["ranking","men","women"][profile]
			var details=["series","men-trials","women-trials"][profile]
			check(s.save_summary("res://../build/"+name+".csv",profile),"summary")
			check(s.save_csv("res://../build/"+details+".csv",profile),"details")
		panel.cycle_profile()
	check(panel.profile==0,"cycle profiles")
	panel.switch_tab(2)
	for page in 8:
		if page: panel.turn(1)
		for g in 3:
			panel.ground=g
			panel.idx=8
			panel.sync()
			var c=panel.site_rows[panel.selected].cases[g]
			panel.replay()
			check(lab.weather==s.grounds[g] and lab.hook_force()==c.hook,"weather and hook")
			var expected=s.model_for(c).evaluate(C.pose(c,c.v,8))
			check(lab.sliders[0].value==8 and lab.result.state==expected.state,"editor state")
			if expected.holds: check(absf(lab.result.effort-expected.effort)<0.001,"editor effort")
			check(lab.parameters().slice(2,6)==c.v.map(func(value): return float(value)) and lab.mode==c.mode,"pose")
			if c.points.size()>8 and not c.points[8].is_empty():
				check(lab.card.score==c.points[8][0],"card points")
			panel.open()
			check(panel.run==s,"preserve comparison")
	panel.restore()
	check(lab.parameters()==start,"restore")
	var file=FileAccess.open("res://../build/series.csv",FileAccess.READ)
	var header=file.get_csv_line(";")
	var count=0
	for row in s.rankings[0].rows:
		for c in row.cases:
			var fields=file.get_csv_line(";")
			check(fields.size()==header.size() and fields[-1]==C.VERSION,"CSV schema")
			check(fields[24].to_float()==c.hook and fields[27].to_float()==s.ankle_limit,"CSV hook and ankle")
			check(fields[9]==s.grounds[c.g].name and fields[25].to_float()==s.grounds[c.g].mu,"CSV weather")
			count+=1
	check(count==120 and file.get_position()==file.get_length(),"trial count")
	lab.friction.value=0.41
	lab.hook.value=50
	lab.ankle.value=45
	lab.cap.value=Params.HAND_MIN_N
	var custom=lab.parameters()
	panel.open()
	var manual=panel.run
	check(manual.cap==Params.HAND_MIN_N and manual.ankle_limit==45,"custom limits")
	check(manual.grounds==Params.WEATHER,"standard weather across profiles")
	panel.restore()
	check(lab.parameters()==custom,"restore custom weather")
	await check_legacy()
	print("Series failures: ",errors)
	quit(1 if errors else 0)
