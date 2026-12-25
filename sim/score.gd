extends RefCounted

const Params=preload("res://parameters.gd")
const Flight=preload("res://flight.gd")

static func sample(p,trial,weather):
	var r={"state":trial.state,"knee":trial.knees.max(),"hip":trial.hips.max(),"elbow":trial.elbows.max(),"hands":trial.effort}
	r.merge(Flight.new(p,p.support_mode,weather).summary())
	return r

static func jet(profile,male,female):
	return [(male+female)/2.0,male,female,0.0][profile]

# The cap already includes the profile factor. No stream uses the base body.
static func loads(r,profile,cap):
	var body=0 if profile==3 else profile
	var leg_scale=Params.LEG_MOMENT_NM*Params.LEG[body]
	var elbow=r.elbow/(Params.ELBOW_MOMENT_NM*Params.ARM[body])
	var hands=r.hands/float(cap) if cap>0 else 0.0
	return [hands,r.knee/leg_scale,r.hip/leg_scale,elbow]

static func reserve(r,profile,cap):
	return Params.RESERVE_POINTS*(1.0-minf(1.0,loads(r,profile,cap).max()))

static func breakdown(r,profile,cap):
	if r.state!="ok": return {}
	var risk=(Params.CARGO_WEIGHT*r.cargo+Params.ROLL_WEIGHT*r.roll+Params.JET_WEIGHT*jet(profile,r.male,r.female))/Flight.N
	var load=reserve(r,profile,cap)
	var shoes=Params.SHOE_POINTS*(1.0-risk)
	return {"load":load,"shoes":shoes,"total":load+shoes}

static func points(r,profile,cap):
	return breakdown(r,profile,cap).get("total")
