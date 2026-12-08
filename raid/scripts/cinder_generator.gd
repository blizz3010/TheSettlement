extends "res://raid/scripts/relay_generator.gd"
## Reuse exact mesh/collision, exclusion, deterministic streams and travel guard.
## Change the landform and ecology, not the tested terrain/collision contract.
const CinderConfig=preload("res://raid/scripts/cinder_config.gd")
func map_name()->String:return "Cinder Basin"
func _init(settings:Resource=null):
	super(settings if settings!=null else CinderConfig.new())
	noise.frequency=0.009
	noise.fractal_octaves=3
	forest.frequency=0.021
func base_height(p:Vector2)->float:
	var basin=-2.6*exp(-pow(p.x/105.0,2.0)-pow(p.y/92.0,2.0))
	var escarpment=4.3*exp(-pow((p.x+100.0)/65.0,2.0)-pow((p.y+80.0)/65.0,2.0))
	var dunes=0.7*sin(p.x*0.032+p.y*0.016)*cos(p.y*0.019)
	var rim=pow(clampf((maxf(absf(p.x),absf(p.y))-139.0)/48.0,0.0,1.0),1.7)*30.0
	return 6.0+basin+escarpment+dunes+noise.get_noise_2d(p.x,p.y)*config.terrain_amplitude+rim
const TRAIL_EDGE_IN:=3.6   # trail tint at full strength within this distance of a route (v2: 2.4)
const TRAIL_EDGE_OUT:=4.1  # trail tint faded to 0 beyond this distance (v2: 4.5)
func ground_color(p:Vector2)->Color:
	var mineral=clampf(0.5+forest.get_noise_2d(p.x,p.y)*0.65,0.0,1.0)
	var salt=1.0-smoothstep(32.0,96.0,Vector2(p.x*0.85,p.y*1.15).length())
	var ash=Color("977452").lerp(Color("c8a576"),mineral)
	var ground=ash.lerp(Color("d8d4b6"),salt*0.88)
	var basalt=smoothstep(0.24,0.65,slope_at(p))
	ground=ground.lerp(Color("49464a"),basalt*0.85)
	# v3: route trails only. The POI / spawn / extraction pad term no longer takes the trail tint, so clearings stay pale salt.
	# Sharper edge: the falloff band moves out from 2.4-4.5 m to 3.6-4.1 m, so the partial-weight orange rim is narrower
	# and the trail body stays at full strength out to 3.6 m (centre unchanged).
	var trail=1.0-smoothstep(TRAIL_EDGE_IN,TRAIL_EDGE_OUT,route_distance(p))
	return ground.lerp(Color("000000"),trail*0.78)
func placements(kind:String)->Array:
	var candidates:Array=super.placements(kind)
	# The heart of the basin is sparse, open salt; tall plants gather at the rim.
	return candidates.filter(func(item):
		var p=Vector2(item.position.x,item.position.z)
		if kind=="tree":return p.length()>74.0
		if kind=="grass":return p.length()>58.0
		return true)
