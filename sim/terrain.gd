extends RefCounted

var noise=FastNoiseLite.new()

func _init():
	noise.seed=106
	noise.frequency=1.48

func ground(x:float,z:float) -> float:
	var r=Vector2(x,z).length()
	var wave=noise.get_noise_2d(x,z)*0.23+0.065*sin(x*1.7+z*2.7)
	return smoothstep(0.86,1.10,r)*smoothstep(0.55,2.4,r)*wave-maxf(0,r-1.6)*0.48-maxf(0,r-3.1)*0.34
