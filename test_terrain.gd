extends SceneTree

const Terrain=preload("res://terrain.gd")

const Pose=preload("res://pose.gd")
const Balance=preload("res://balance.gd")

func _init():
	var terrain=Terrain.new()
	var errors=0
	for point in [[0,0,0],[1,0.5,0.00837629869186],[-2,1,-0.30124391784451],
			[3,-2.5,-1.33243502270217],[0.3,4,-1.54827920485198]]:
		var y=terrain.ground(point[0],point[1])
		if not is_finite(y) or abs(y-point[2])>1e-6:
			printerr("Terrain ",point," got ",y)
			errors+=1
	for mode in 4:
		var preset=Pose.PRESETS[mode]
		for angle in range(30,46):
			for yaw in range(0,361,15):
				var p=Pose.new(mode,angle,yaw,preset[0],preset[1])
				for corner in Balance.corners(p):
					if absf(p.normal.dot(corner))>1e-6 or terrain.ground(corner.x,corner.z)!=0:
						errors+=1
				if mode>=2 and p.issue=="":
					for leg in p.limbs:
						var palm=leg[6]-Vector3.UP*0.042
						if p.normal.dot(palm)/p.normal.y<=terrain.ground(palm.x,palm.z):
							if errors<4: printerr("buried palm ",[mode,angle,yaw,palm])
							errors+=1
	print("Terrain failures: ",errors)
	quit(1 if errors else 0)
