extends Control
const Params=preload("res://parameters.gd")

const MINT="65edc7"
const GOLD="ffca68"
const DIM="bdd0dd"
const REFERENCES=[["Сидя",90,100],["С наклоном",60,99],["Присед",Params.SQUAT_REFERENCE_DEG,126]]
var host

func setup(lab):
	host=lab
	size=Vector2(410,680)
	hide()

func label_at(x,y,value,px=17,color="f1f6fa"):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(color))

func segment(a,b,col,w):
	draw_line(a,b,Color(col),w,true)
	for pt in [a,b]: draw_circle(pt,w/2.0,Color(col),true,-1,true)

func side(point):
	return Vector2(point.x,-point.y)

func profile(p):
	var origin=Vector2(153,219)
	var spine=side(p.chest-p.hip)
	var leg=p.limbs[0]
	var thigh=side(leg[1]-leg[0])
	var start=spine.angle()
	var end=start+spine.angle_to(thigh)
	var scale_px=239.0
	var shoulder=origin+spine*scale_px
	var knee=origin+thigh*scale_px
	draw_dashed_line(origin,origin+Vector2.UP*128,Color("78919f"),1.5,5)
	segment(origin,shoulder,"f6a05d",14)
	segment(origin,knee,"b4cad9",14)
	segment(knee,knee+side(leg[2]-leg[1]).normalized()*40,"849faf",9)
	draw_circle(origin,16,Color(MINT))
	draw_circle(origin,7,Color("10212b"))
	draw_arc(origin,59,minf(start,end),maxf(start,end),42,Color(GOLD),4,true)
	label_at(31,225,"Таз",19,MINT)
	draw_line(Vector2(73,219),origin-Vector2(20,0),Color(MINT),2)
	label_at(297,177,"%.1f°"%p.trunk_thigh(0),25,GOLD)
	label_at(296,201,"слева",15,DIM)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("142631"))
	label_at(20,36,"Таз и положение бёдер",24)
	var p=host.pose
	if p.issue=="":
		label_at(20,70,"Высота таза %.0f см   ·   сдвиг %+.0f см"%[p.hip.y*100,host.sliders[4].value],17,MINT)
		profile(p)
		label_at(20,318,"Корпус и бедро   Л %.1f°   П %.1f°"%[p.trunk_thigh(0),p.trunk_thigh(1)],18)
		label_at(20,350,"Отклонение от %s°     %.1f°"%[str(Params.SQUAT_REFERENCE_DEG).replace(".",","),p.squat_gap()],19,MINT)
	else:
		label_at(20,172,"Поза недоступна",22,GOLD)
		label_at(20,205,"Углы не рассчитаны",18,DIM)
	draw_line(Vector2(20,371),Vector2(390,371),Color("425662"))
	label_at(20,403,"Аноректальный угол",22)
	label_at(20,430,"Средние в исследовании, 6 участников",16,DIM)
	for i in 3:
		var r=REFERENCES[i]
		var center=Vector2(66+135*i,497)
		var a=-PI/2
		var b=a+deg_to_rad(r[2])
		for angle in [a,b]:
			segment(center,center+Vector2.from_angle(angle)*40,"a3cbdb",8)
		draw_arc(center,24,a,b,40,Color(GOLD),3,true)
		var x=center.x
		label_at(x-29,566,"%d°"%r[2],23,GOLD)
		label_at(x-[20,46,33][i],592,r[0],16)
		label_at(x-25,615,str(r[1])+"°",16,MINT)
	label_at(19,642,"Внизу — угол между корпусом и бедром.",16,DIM)
	label_at(19,665,"Sakakibara и соавт., 2010  ·  PMID 26676214",15,DIM)
