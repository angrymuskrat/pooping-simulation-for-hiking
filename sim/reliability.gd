extends RefCounted

const Contact=preload("res://contact_test.gd")
const Params=preload("res://parameters.gd")
const Pose=preload("res://pose.gd")
const Evaluation=preload("res://evaluation.gd")
enum { SELECTION, FINAL }
const SEEDS=[251101,251102]
const Z95=1.959963984540054

var offsets=[]

func _init(stage:int):
	var rng=RandomNumberGenerator.new()
	rng.seed=SEEDS[stage]
	for i in (Params.SELECTION_COUNT if stage==SELECTION else Params.FINAL_COUNT):
		var sample=[rng.randfn(0,Params.YAW_SIGMA_DEG),rng.randfn(0,Params.HEIGHT_SIGMA_CM),
			rng.randfn(0,Params.LEAN_SIGMA_DEG),rng.randfn(0,Params.SHIFT_SIGMA_CM),
			1.0+rng.randfn(0,Params.MU_RELATIVE_SIGMA)]
		sample.make_read_only()
		offsets.append(sample)
	offsets.make_read_only()

static func summary(successes:int,total:int) -> Dictionary:
	var rate=float(successes)/total
	var z2=Z95*Z95
	var center=(successes+z2/2)/(total+z2)
	var radius=Z95*sqrt(successes*(1-rate)+z2/4)/(total+z2)
	var holds=successes*100>=Params.RELIABILITY_PERCENT*total
	return {"successes":successes,"total":total,"rate":rate,"low":maxf(0,center-radius),"high":minf(1,center+radius),
		"holds":holds,"state":"ok" if holds else "below_threshold","cause":"" if holds else "below_threshold"}

func at_slope(p,model,angle:float) -> Dictionary:
	return count_trials(p,model,angle,0,offsets.size())

func count_trials(p,model,angle,first,last,known=null,threshold_only=false):
	var v=p.settings
	var successes=0
	var unresolved=[]
	var required=ceili((last-first)*Params.RELIABILITY_PERCENT/100.0)
	var valid=is_finite(model.limit) and model.limit>=0 and is_finite(model.palm_mu) and model.palm_mu>=0 and is_finite(model.hook) and model.hook>=0
	var trial=Evaluation.new(model.mu,model.enabled,model.limit,model.palm_mu,model.hook,model.ankle,model.rays)
	for i in range(first,last):
		if threshold_only:
			if successes>=required: return {"holds":true,"state":"ok","cause":""}
			if successes+unresolved.size()+last-i<required:
				return {"holds":false,"state":"below_threshold","cause":"below_threshold"}
		if known!=null and known[i]!=0:
			if known[i]==1: successes+=1
			continue
		var d=offsets[i]
		var variant=Pose.new(p.support_mode,angle,fposmod(v[0]+d[0],360),v[1]+d[1],v[2]+d[2],v[3]+d[3],p.body)
		trial.mu=model.mu*d[4]
		var certificate=0
		if valid and trial.mu>=0 and is_finite(trial.mu):
			var grip=Evaluation.Balance.has_grip(variant,trial.mu)
			if not variant.rejection(model.ankle).is_empty(): certificate=-1
			elif grip and variant.margin>=-1e-7: certificate=1
			elif not trial.enabled or variant.support_mode==0: certificate=-1
			elif not grip: certificate=Contact.check(variant,trial)
			if certificate<0:
				if known!=null: known[i]=2
				continue
		if certificate==0 and not trial.certifies_support(variant):
			if threshold_only:
				unresolved.append([variant,trial.mu,i])
				continue
			var result=trial.evaluate(variant)
			if result.state=="error": return result
			if not result.holds: continue
		successes+=1
		if known!=null: known[i]=1
	# Only the final reported slope needs an exact count. Resolve expensive
	# contacts until even the opposite outcome of all remaining trials cannot change the decision.
	while not unresolved.is_empty():
		if successes>=required: return {"holds":true,"state":"ok","cause":""}
		if successes+unresolved.size()<required:
			return {"holds":false,"state":"below_threshold","cause":"below_threshold"}
		var item=unresolved.pop_back()
		trial.mu=item[1]
		var result=trial.evaluate(item[0])
		if result.state=="error": return result
		if result.holds:
			successes+=1
			if known!=null: known[item[2]]=1
	return summary(successes,last-first)

func assess(p,model,hook_cache=null) -> Dictionary:
	return scan(p,model,hook_cache,false)

func competition_range(p,model,hook_cache=null) -> Dictionary:
	return scan(p,model,hook_cache,true)

func candidate(p,model,hook_cache,leader) -> Dictionary:
	var required=0
	if leader!=null:
		required=maxi(0,floori(leader-Params.SLOPE_TIE_DEG))
	return scan(p,model,hook_cache,true,required)

func scan(p,model,hook_cache,threshold_only,required=-1) -> Dictionary:
	var samples={}
	var previous=null
	if hook_cache!=null and p.support_mode>=2:
		var key=[p.support_mode,p.body,p.settings,model.mu,model.palm_mu,model.enabled,model.limit,model.ankle,model.rays,offsets.size()]
		if not hook_cache.has(key) or not is_finite(model.hook) or hook_cache[key].hook>model.hook:
			hook_cache[key]={"angles":{}}
		hook_cache[key].hook=model.hook
		previous=hook_cache[key].angles
	var sample=func(angle:float):
		if samples.has(angle): return samples[angle]
		var stats
		if previous==null:
			stats=count_trials(p,model,angle,0,offsets.size(),null,threshold_only)
		else:
			if not previous.has(angle):
				previous[angle]=PackedByteArray()
				previous[angle].resize(offsets.size())
			stats=count_trials(p,model,angle,0,offsets.size(),previous[angle],threshold_only)
		samples[angle]=stats
		return stats
	# Every contender must pass both zero and the whole degree below the tie cutoff.
	if required>0:
		for angle in [0,required]:
			var test=sample.call(angle)
			if not test.holds:
				return {"last_ok":null,"cause":test.cause,"failed_at":angle}
	var result=Evaluation.scan(sample)
	if required>=0: return result
	result.last_success=null if result.last_ok==null else samples[float(result.last_ok)]
	if result.last_success!=null and not result.last_success.has("successes"):
		var known=previous[float(result.last_ok)] if previous!=null else null
		result.last_success=count_trials(p,model,result.last_ok,0,offsets.size(),known)
		if result.last_success.state=="error":
			return {"cause":"error","failed_at":result.last_ok,"last_ok":null,"last_success":null}
	result.first_failure=samples[float(result.failed_at)] if result.cause=="below_threshold" else null
	return result
