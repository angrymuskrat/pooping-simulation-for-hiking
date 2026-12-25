extends SceneTree
const Pose = preload("res://pose.gd")
var failures := 0

func check(condition, message):
	if not condition:
		failures += 1
		if failures<=5: printerr(message)

func _init():
	var boundary=Pose.new(0,0,0,48,32)
	for side in 2:
		var leg=boundary.limbs[side]
		var original=leg[1]
		for angle in [40,41]:
			leg[1]=leg[2]+Vector3.UP.rotated(Vector3.FORWARD,deg_to_rad(angle))*0.43+Vector3.BACK*0.04
			check(abs(boundary.ankle_angle(side)-angle)<0.0001,"longitudinal projection")
			var reason=boundary.exclusion(40)
			check(reason=="" if angle==40 else reason.contains("Голеностоп"),"ankle %d° side %d: %s"%[angle,side,reason])
		leg[1]=original
	check(boundary.exclusion(NAN)!="","non-finite ankle limit")
	var bent=Pose.new(0,15,45,68,10,-12)
	check(bent.issue=="" and bent.exclusion().contains("Колено"),"knee outside squat range")
	var rear=Pose.new(3,0,0,45,5)
	check(rear.exclusion()=="","rear support before intersection")
	rear.limbs[1][5].y=rear.hands.y-0.01
	check(rear.exclusion()=="Локоть ниже опоры","rear elbow intersection")
	var count=0
	for mode in 4:
		var preset = Pose.PRESETS[mode]
		for slope in [0,8,15,30]:
			for yaw in range(0,361,15):
				var p=Pose.new(mode,slope,yaw,preset[0],preset[1])
				check(p.issue=="",p.issue)
				check(abs(p.mass-1.0)<0.00001,"mass")
				check(abs(p.foot_point.dot(p.normal))<0.00001,"projection")
				check(p.com.is_finite(),"non-finite")
				for limb in p.limbs:
					check(abs(limb[3].dot(p.normal))<0.00001,"foot")
					for i in [0,1,4,5]:
						var length=[0.44,0.43,0,0,0.315,0.335][i]
						check(abs(limb[i].distance_to(limb[i+1])-length)<0.00001,"limb")
				var mirror=Pose.new(mode,slope,360-yaw,preset[0],preset[1])
				check(abs(p.ankle_angle(0)-mirror.ankle_angle(1))<0.0001,"mirror ankle")
				check(abs(p.margin-mirror.margin)<0.00001,"mirror")
				count+=1
	check(Pose.new(3,0,0,68,55).issue!="","unreachable arm")
	print("Checked ",count," poses. Failures: ",failures)
	quit(1 if failures else 0)
