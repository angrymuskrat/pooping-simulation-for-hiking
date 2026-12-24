extends RefCounted

# Metres, +X forward, +Y up, Z across the stance.
const UP = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
const PRESETS = [[48,32], [46,12], [60,46], [45,5]]
var normal: Vector3
var sole: Basis
var hip: Vector3
var chest: Vector3
var head: Vector3
var hands: Vector3
var limbs := []
var com := Vector3.ZERO
var foot_point: Vector3
var issue := ""
var margin := INF
# ANSUR II group means. External measurements scale the reference rig.
const KG=[75.0,85.524,67.7582]
const HEIGHT=[1760.0,1756.215,1628.473]
const BREADTH=[345.733,345.733,353.837]
const ARM=[1.0,1.0,0.52]
const LEG=[1.0,1.0,0.66]
var body=0
var kg=75.0
static func joint_cost(i,knee,hip_moment,elbow):
	return 0.125*(knee+hip_moment)/(100*LEG[i])+0.05*elbow/(40*ARM[i])

var mass := 0.0

func weigh(p: Vector3, fraction: float):
	com += p * fraction
	mass += fraction

func joint(a: Vector3, b: Vector3, pole: Vector3, upper: float, lower: float, error: String) -> Vector3:
	var d = a.distance_to(b)
	if d > upper+lower or d < abs(upper-lower):
		issue = error
		return a + (b-a).normalized()*upper
	var axis = (b-a)/d
	var along = (upper*upper-lower*lower+d*d)/(2*d)
	return a + axis*along + pole.slide(axis).normalized()*sqrt(maxf(0,upper*upper-along*along))

func _init(mode: int, slope: float, yaw: float, height: float, lean: float, shift:float=0.0,profile=0):
	body=profile
	kg=KG[body]
	var female=body==2
	var torso=856.626/918.29 if female else 1.0
	var thigh=(845.351-437.768)/(900.931-468.207) if female else 1.0
	var shank=437.768/468.207 if female else 1.0
	var arm=334.298/363.71 if female else 1.0
	var forearm=439.862/480.214 if female else 1.0
	var shoulders=365.349/415.676 if female else 1.0
	var angle = deg_to_rad(yaw)
	var uphill = X*cos(angle)+Z*sin(angle)
	normal = (UP-uphill*tan(deg_to_rad(slope))).normalized()
	var forward = (X-UP*normal.x/normal.y).normalized()
	sole = Basis(forward,normal,forward.cross(normal))
	var back = [0.21,0.28,0.013,0.44][mode]
	hip = X*(shift/100.0-back)+UP*height/100.0
	var spine = UP.rotated(-Z,deg_to_rad(lean))
	chest = hip+spine*0.49*torso
	head = chest+spine*0.18*(HEIGHT[body]/HEIGHT[1] if body else 1.0)+X*0.045
	hands = [chest+(X*0.47-UP*0.24)*arm,Vector3(0.35,0.99,0),Vector3(0.71,0.70,0),Vector3(-0.74,0.58,0)][mode]
	weigh(hip.lerp(chest,0.47),0.50)
	weigh(head,0.08)
	for side in [-1,1]:
		var root = hip + Z*side*0.106*(BREADTH[body]/BREADTH[1])
		var foot = sole.z*side*0.205
		var ankle = foot+normal*0.085
		var knee = joint(root,ankle,X+Z*side*0.38,0.44*thigh,0.43*shank,"Стопа вне досягаемости")
		var shoulder = chest+Z*side*0.191*shoulders
		var palm = hands + Z*side*(0.092 if mode==1 else 0.205)
		var pole = -X+UP*0.28 if mode==3 else -UP+Z*side*0.35
		if mode==2:
			pole = Z*side+UP*0.23
		var elbow = joint(shoulder,palm,pole,0.315*arm,0.335*forearm,"Руки не достают до опоры")
		limbs.append([root,knee,ankle,foot,shoulder,elbow,palm])
		weigh(root.lerp(knee,0.43),0.1)
		weigh(knee.lerp(ankle,0.43),0.046)
		weigh(foot+forward*0.052,0.014)
		weigh(shoulder.lerp(elbow,0.45),0.028)
		weigh(elbow.lerp(palm,0.56),0.022)
	com /= mass
	foot_point = com - UP*normal.dot(com)/normal.y
	# Signed distance to the edges of the convex hull of two parallel soles.
	var p = sole.inverse()*foot_point
	margin = minf(minf(p.x+0.095,0.205-p.x),0.265-absf(p.z))
	if mode>=2 and normal.dot(hands-UP*0.05)<0.05:
		issue = "Край валуна ниже склона"
	if mode==1 and head.x+0.113>hands.x-0.045:
		issue = "Голова пересекает ствол"
	if normal.dot(hip)<0.125:
		issue = "Таз касается склона"
	if mode==3 and hip.x-0.121<hands.x+0.099:
		issue = "Таз пересекает валун"
	if mode==2 and head.x+0.113>hands.x-0.099 and head.y-0.142<hands.y-0.042:
		issue = "Голова касается валуна"

func knee_angle(index: int) -> float:
	var l = limbs[index]
	return rad_to_deg((l[1]-l[0]).angle_to(l[2]-l[1]))

# External side-view angle, distinct from both pelvic tilt and the internal angle.
const SQUAT_REFERENCE=22.5

func trunk_thigh(index:int)->float:
	var thigh=limbs[index][1]-limbs[index][0]
	var spine=chest-hip
	return absf(rad_to_deg(Vector2(spine.x,spine.y).angle_to(Vector2(thigh.x,thigh.y))))

func squat_gap()->float:
	return (absf(trunk_thigh(0)-SQUAT_REFERENCE)+absf(trunk_thigh(1)-SQUAT_REFERENCE))*0.5
