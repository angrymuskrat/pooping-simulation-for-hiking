extends RefCounted

const MAX_SLOPE_DEG=45
const SOLE_MU_MIN=0.10
const SOLE_MU_MAX=0.90
const PALM_MU=0.50
# Mud shares the wet rolling assumption.
const WET_ROLLING=0.12
const DRY={"name":"Сухо","mu":0.70,"palm":PALM_MU,"rolling":0.28}
const WET={"name":"Мокро","mu":0.30,"palm":PALM_MU,"rolling":WET_ROLLING}
const MUD={"name":"Грязь","mu":0.15,"palm":PALM_MU,"rolling":WET_ROLLING}
const WEATHER=[DRY,WET,MUD]
const CUSTOM="Своё"

static func weather_label(weather):
	return weather.name+"  μ "+("%.2f"%weather.mu).replace(".",",")

# Combined hand force in N, an adjustable scenario limit.
const HAND_MIN_N=10
const HAND_MAX_N=750
const HAND_STEP_N=10
const HAND_BASE_N=350

# Fixed profile factors (base, male, female). Applying the group ratios to all joints is a model assumption.
# https://pubmed.ncbi.nlm.nih.gov/8477683/
const ARM=[1.0,1.0,0.52]
const LEG=[1.0,1.0,0.66]

# Fixed scoring scales in N·m, not joint failure thresholds.
const LEG_MOMENT_NM=100.0
const ELBOW_MOMENT_NM=40.0
const RESERVE_POINTS=70.0
const SHOE_POINTS=30.0
const CARGO_WEIGHT=0.5
const ROLL_WEIGHT=0.25
const JET_WEIGHT=0.25

# Assumed limits of the squat.
const KNEE_MIN_DEG=70
const KNEE_MAX_DEG=155

# External trunk-thigh angle in the squat condition, not the internal angle.
# https://pubmed.ncbi.nlm.nih.gov/26676214/
const SQUAT_REFERENCE_DEG=22.5

const SLOPE_TIE_DEG=0.5

const HOOK_FRACTIONS=[0.0,0.5,1.0]
const HOOK_MAX_N=HAND_BASE_N

const ANKLE_MIN_DEG=30
const ANKLE_DEFAULT_DEG=40
const ANKLE_MAX_DEG=50

# Assumed independent Gaussian deviations, not measured population data.
const RELIABILITY_PERCENT=90
const SELECTION_COUNT=100
const FINAL_COUNT=400
const HEIGHT_SIGMA_CM=2
const SHIFT_SIGMA_CM=2
const LEAN_SIGMA_DEG=3
const YAW_SIGMA_DEG=5
const MU_RELATIVE_SIGMA=0.10

static func hand_limit(base:float,body:int) -> float:
	return base*ARM[body]
