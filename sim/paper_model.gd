extends RefCounted

# Hypothetical curves at two sheets: dry / saturated (N), load sharing
# exponent, carried mass per sheet (g), and reference displacement (mm).
const SAMPLES = [
	["A   ·   2 слоя", 12.0,2.0,0.84,0.70,12.0],
	["B   ·   3 слоя", 15.0,6.0,0.90,1.05,9.0],
	["C   ·   салфетка",8.0,1.0,0.78,1.65,15.0]
]
const MAX_COUNT=6
var sample=0
var count=2
var wet=0.4
var set_wet=0.4
var load_n=6.0
var running=false
var torn=false
var opening=0.0
var rate=0.0

static func strength(index:int,sheets:int,moisture:float)->float:
	var params=SAMPLES[index]
	return lerpf(params[1],params[2],moisture)*pow(sheets/2.0,params[3])

static func lightest(force:float,moisture:float):
	var best={}
	for i in SAMPLES.size():
		for n in range(1,MAX_COUNT+1):
			var mass=SAMPLES[i][4]*n
			if strength(i,n,moisture)>force and (best.is_empty() or mass<best.mass):
				best={"material":i,"count":n,"mass":mass}
	return best

func limit():
	return strength(sample,count,wet)

func deflection():
	# Calibrated to the concept illustration only. Extra water softens the stack.
	return SAMPLES[sample][5]*pow(load_n/6.0,0.65)*pow(2.0/count,0.58)*(0.72+0.70*wet)

func fresh():
	torn=false
	opening=0.0
	load_n=0.0
	running=false
	wet=set_wet

func press():
	if torn:
		fresh()
		return
	running=not running
	rate=maxf(1.0,limit()/4.0)

func check_break():
	if not torn and load_n>=limit():
		load_n=limit()
		torn=true
		running=false
		set_wet=wet

func step(dt):
	if torn:
		opening=minf(1,opening+dt*2.7)
		return
	# Both threshold and applied force vary linearly until wetting stops.
	# Locate the first crossing inside a step, even at low frame rates.
	var duration=minf(dt,absf(wet-set_wet)/0.52)
	var old_gap=limit()-load_n
	var next_wet=move_toward(wet,set_wet,dt*0.52)
	var speed=rate if running else 0.0
	var new_gap=strength(sample,count,next_wet)-load_n-speed*duration
	if new_gap<=0.0 and old_gap>0.0:
		wet=lerpf(wet,next_wet,old_gap/(old_gap-new_gap))
		load_n=limit()
	else:
		wet=next_wet
		load_n+=speed*dt
	check_break()
