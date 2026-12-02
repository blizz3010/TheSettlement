extends Node
# Item 16 icon renderer. Renders an item's real in-game model to a transparent PNG.
# Mid-stylized look: fixed 3/4 orthographic view, warm soft key, cool fill, teal rim light
# and a thin dark outline added in image space. Uses only existing models/builders; no pinned edits.
const ClothingPreview=preload("res://scripts/clothing_preview.gd")
const FishingVisuals=preload("res://scripts/fishing_trader_visuals.gd")
const RENDER:=512
const OUT:=256
const FILL:=0.80          # longest projected side fills 80% of the frame
const PITCH:=28.0         # camera looks down this many degrees
const OUTLINE_PX:=4       # at RENDER size (2 px at OUT size)
const OUTLINE_COLOR:=Color("0b1412")

# Every sample row names the exact model source it renders. "keep" isolates the sold
# material surfaces of a counter display (e.g. the rocks on Rook's ore tray, not the tray).
const ITEMS:={
	"timber":{"trader":"Rook","name":"Timber","src":"glb","path":"res://assets/trader_display/timber_bundle.glb","yaw":-30.0},
	"stone":{"trader":"Rook","name":"Stone","src":"glb","path":"res://assets/trader_display/stone_ore_tray.glb","keep":["Grey_rock"],"tint":{"Grey_rock":[0.27,0.29,0.25,0.95]},"yaw":-35.0},
	"metal":{"trader":"Rook","name":"Metal scrap","src":"glb","path":"res://assets/trader_display/scrap_display_rack.glb","keep":["Forged_scrap_steel"],"yaw":-35.0},
	"crafting_guide":{"trader":"Rook","name":"Free crafting guide","src":"glb","path":"res://assets/trader_items/crafting_guide.glb","yaw":-30.0},
	"pickaxe_preview":{"trader":"Rook","name":"Pickaxe","src":"glb","path":"res://assets/trader_items/pickaxe_preview.glb","yaw":-40.0},
	"scythe_preview":{"trader":"Rook","name":"Scythe","src":"glb","path":"res://assets/trader_items/scythe_preview.glb","yaw":-25.0},
	"building_plans_preview":{"trader":"Rook","name":"Supply crate plan","src":"glb","path":"res://assets/trader_items/building_plans_preview.glb","yaw":-40.0},
	"helmet_basic":{"trader":"Psy","name":"Basic helmet","src":"glb","path":"res://assets/market_detail/psy_visor_helmet.glb","yaw":-35.0},
	"armor_basic_vest":{"trader":"Psy","name":"Basic armor vest","src":"glb","path":"res://assets/market_detail/psy_field_vest.glb","yaw":-30.0},
	"backpack_basic":{"trader":"Psy","name":"Field pack","src":"glb","path":"res://assets/market_detail/psy_expedition_pack.glb","yaw":-35.0},
	"rig_basic":{"trader":"Psy","name":"Utility rig","src":"glb","path":"res://assets/trader_items/rig_basic.glb","yaw":-30.0},
	"basic_jacket":{"trader":"Tailor","name":"Basic jacket","src":"glb","path":"res://assets/trader_items/basic_jacket.glb","yaw":-30.0},
	"basic_pants":{"trader":"Tailor","name":"Basic pants","src":"glb","path":"res://assets/trader_items/basic_pants.glb","yaw":-30.0},
	"basic_gloves":{"trader":"Tailor","name":"Basic gloves","src":"glb","path":"res://assets/trader_items/basic_gloves.glb","yaw":-40.0},
	"basic_boots":{"trader":"Tailor","name":"Basic boots","src":"glb","path":"res://assets/trader_items/basic_boots.glb","yaw":-35.0},
	"cloth_linen":{"trader":"Tailor","name":"Linen cloth","src":"glb","path":"res://assets/trader_items/cloth_linen.glb","yaw":-35.0},
	"thread_spool":{"trader":"Tailor","name":"Thread spool","src":"glb","path":"res://assets/trader_items/thread_spool.glb","yaw":-30.0},
	"pattern_basic_gloves":{"trader":"Tailor","name":"Basic gloves pattern","src":"glb","path":"res://assets/trader_items/pattern_sheet.glb","multiply":[0.95,0.90,0.78],"yaw":-20.0},
	"pattern_basic_pants":{"trader":"Tailor","name":"Basic pants pattern","src":"glb","path":"res://assets/trader_items/pattern_sheet.glb","multiply":[0.90,0.82,0.68],"yaw":-20.0},
	"pattern_basic_jacket":{"trader":"Tailor","name":"Basic jacket pattern","src":"glb","path":"res://assets/trader_items/pattern_sheet.glb","multiply":[0.78,0.88,0.86],"yaw":-20.0},
	"shirt_basic":{"trader":"Tailor","name":"Basic shirt","src":"glb","path":"res://assets/trader_items/shirt_basic.glb","yaw":-30.0},
	"dye_palette_future":{"trader":"Tailor","name":"Pigment packets","src":"glb","path":"res://assets/trader_items/dye_palette_future.glb","yaw":-35.0},
	"fishing_pole":{"trader":"Fishing","name":"Basic fishing pole","src":"glb","path":"res://assets/trader_items/fishing_pole.glb","yaw":-20.0},
	"bait_portion":{"trader":"Fishing","name":"Bait portion","src":"glb","path":"res://assets/trader_items/bait_portion.glb","yaw":-35.0},
	# TASKS item 13: raid salvage sold at Atlas (tools/blender_midstyle/build_salvage_items.py).
	"salvage_copper_wire":{"trader":"Atlas","name":"Copper wire bundle","src":"glb","path":"res://raid/assets/salvage/salvage_copper_wire.glb","yaw":-30.0},
	"salvage_sensor":{"trader":"Atlas","name":"Sensor module","src":"glb","path":"res://raid/assets/salvage/salvage_sensor.glb","yaw":-35.0},
	"salvage_capacitor":{"trader":"Atlas","name":"Relay capacitor","src":"glb","path":"res://raid/assets/salvage/salvage_capacitor.glb","yaw":-30.0},
	"salvage_survey_drive":{"trader":"Atlas","name":"Sealed survey drive","src":"glb","path":"res://raid/assets/salvage/salvage_survey_drive.glb","yaw":-35.0},
	"salvage_power_cell":{"trader":"Atlas","name":"Field power cell","src":"glb","path":"res://raid/assets/salvage/salvage_power_cell.glb","yaw":-30.0},
	"salvage_research_core":{"trader":"Atlas","name":"Research core","src":"glb","path":"res://raid/assets/salvage/salvage_research_core.glb","yaw":-35.0},
	# TASKS item 22, PR D: raid-only quick-use supply (tools/blender_midstyle/build_field_dressing.py).
	"field_dressing":{"trader":"Raid","name":"Field dressing","src":"glb","path":"res://raid/assets/supplies/field_dressing.glb","yaw":-30.0},
	# TASKS item 22, gear PR F: raid-only part for Psy's T3 -> T4 upgrade (tools/blender_midstyle/build_composite_insert.py).
	"composite_insert":{"trader":"Raid","name":"Composite insert","src":"glb","path":"res://raid/assets/gear_parts/composite_insert.glb","yaw":-28.0},
	# TASKS item 22, gear art E0: tiered gear with real art (raid/scripts/gear_tiers/gear_art.gd), LOD0 at rest.
	"gear_helmet_t3":{"trader":"Psy","name":"T3 Warden Helm","src":"gear","yaw":-32.0},
	"gear_body_armor_t3":{"trader":"Psy","name":"T3 Bulwark Carrier","src":"gear","yaw":-28.0},
	"gear_helmet_t1":{"trader":"Psy","name":"T1 Shell Cap","src":"gear","yaw":-32.0},
	"gear_body_armor_t1":{"trader":"Psy","name":"T1 Padded Vest","src":"gear","yaw":-28.0},
	"gear_helmet_t2":{"trader":"Psy","name":"T2 Riveted Helm","src":"gear","yaw":-32.0},
	"gear_body_armor_t2":{"trader":"Psy","name":"T2 Scrapplate Vest","src":"gear","yaw":-28.0},
	"gear_helmet_t4":{"trader":"Psy","name":"T4 Crestline Helm","src":"gear","yaw":-32.0},
	"gear_body_armor_t4":{"trader":"Psy","name":"T4 Ridgeline Composite","src":"gear","yaw":-28.0},
	"gear_visor_t1":{"trader":"Psy","name":"T1 Clip Shade","src":"gear","yaw":-32.0},
	"gear_visor_t2":{"trader":"Psy","name":"T2 Polycarb Shield","src":"gear","yaw":-32.0},
	"gear_visor_t3":{"trader":"Psy","name":"T3 Smoked Faceguard","src":"gear","yaw":-32.0},
	"gear_visor_t4":{"trader":"Psy","name":"T4 Prism Faceguard","src":"gear","yaw":-32.0},
	# Gear art E2: headset, face cover, rig, backpack (packs from behind, so the pockets and stencil read).
	"gear_headset_t1":{"trader":"Psy","name":"T1 Earmuff Set","src":"gear","yaw":-40.0},
	"gear_face_cover_t1":{"trader":"Psy","name":"T1 Cloth Wrap","src":"gear","yaw":-32.0},
	"gear_tactical_rig_t1":{"trader":"Psy","name":"T1 Strap Rig","src":"gear","yaw":-28.0},
	"gear_backpack_t1":{"trader":"Psy","name":"T1 Satchel","src":"gear","yaw":152.0},
	"gear_headset_t2":{"trader":"Psy","name":"T2 Relay Cans","src":"gear","yaw":-40.0},
	"gear_face_cover_t2":{"trader":"Psy","name":"T2 Filter Mask","src":"gear","yaw":-32.0},
	"gear_tactical_rig_t2":{"trader":"Psy","name":"T2 Pouch Rig","src":"gear","yaw":-28.0},
	"gear_backpack_t2":{"trader":"Psy","name":"T2 Field Pack","src":"gear","yaw":152.0},
	"gear_headset_t3":{"trader":"Psy","name":"T3 Signal Hearing Set","src":"gear","yaw":-40.0},
	"gear_face_cover_t3":{"trader":"Psy","name":"T3 Respirator Half-mask","src":"gear","yaw":-32.0},
	"gear_tactical_rig_t3":{"trader":"Psy","name":"T3 Assault Rig","src":"gear","yaw":-28.0},
	"gear_backpack_t3":{"trader":"Psy","name":"T3 Hauler Pack","src":"gear","yaw":152.0},
	"gear_headset_t4":{"trader":"Psy","name":"T4 Echoline Set","src":"gear","yaw":-40.0},
	"gear_face_cover_t4":{"trader":"Psy","name":"T4 Sealed Respirator","src":"gear","yaw":-32.0},
	"gear_tactical_rig_t4":{"trader":"Psy","name":"T4 Modular Rig","src":"gear","yaw":-28.0},
	"gear_backpack_t4":{"trader":"Psy","name":"T4 Expedition Frame","src":"gear","yaw":152.0},
}
var viewport:SubViewport
var stage:Node3D
var camera:Camera3D
var _garment_source

func _ready():
	viewport=SubViewport.new();viewport.size=Vector2i(RENDER,RENDER);viewport.transparent_bg=true
	viewport.msaa_3d=Viewport.MSAA_4X;viewport.own_world_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var root=Node3D.new();root.name="IconStudio";viewport.add_child(root)
	var env=Environment.new();env.background_mode=Environment.BG_CLEAR_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("c9d3cf");env.ambient_light_energy=_f("TI_AMB",0.30)
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.tonemap_exposure=_f("TI_EXP",1.0)
	var we=WorldEnvironment.new();we.environment=env;root.add_child(we)
	_light(root,"Key",Vector3(-42,-38,0),Color("fff0dc"),_f("TI_KEY",0.95),true)
	_light(root,"Fill",Vector3(-12,140,0),Color("b9c9dc"),_f("TI_FILL",0.25),false)
	_light(root,"Rim",Vector3(-25,180,0),Color("bfeee4"),_f("TI_RIM",1.0),false) # from behind, toward camera
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.current=true;camera.near=0.05;camera.far=60
	root.add_child(camera)
	stage=Node3D.new();stage.name="Item";root.add_child(stage)

func _f(k:String,d:float)->float:
	var v=OS.get_environment(k)
	return d if v.is_empty() else float(v)

func _light(root:Node3D,n:String,rot:Vector3,c:Color,e:float,shadow:bool):
	var l=DirectionalLight3D.new();l.name=n;l.rotation_degrees=rot;l.light_color=c;l.light_energy=e
	l.shadow_enabled=shadow;l.directional_shadow_max_distance=12.0;l.shadow_blur=2.0;l.shadow_bias=0.03
	root.add_child(l)

func build(id:String)->Node3D:
	var spec:Dictionary=ITEMS[id];var holder=Node3D.new();holder.name=id
	match spec.src:
		"glb":
			if not ResourceLoader.exists(spec.path):
				push_error("trader icon model missing: "+str(spec.path));return holder
			var packed=load(spec.path)
			if packed==null:
				push_error("trader icon model failed to load: "+str(spec.path));return holder
			var scene=packed.instantiate();holder.add_child(scene)
			if spec.has("keep"):_isolate(scene,spec.keep,spec.get("tint",{}))
			if spec.has("multiply"):_multiply(scene,spec.multiply)
		"garment":
			if _garment_source==null:
				_garment_source=ClothingPreview.new();_garment_source.visible=false;add_child(_garment_source)
			var src:Node3D=_garment_source.garments[spec.slot]
			var copy:Node3D=src.duplicate();copy.visible=true
			if spec.has("side"):
				for c in copy.get_children():
					if signf(c.position.x)!=float(spec.side):c.free()
			holder.add_child(copy)
		"gear":
			var art=preload("res://raid/scripts/gear_tiers/gear_art.gd").build(id,0)
			if art!=null:
				holder.add_child(art)
				for mi in art.find_children("*","MeshInstance3D",true,false):
					if not mi.visible:mi.free()
		"rod":
			FishingVisuals.rod(holder,Vector3(-0.55,-0.62,0),Vector3(0.55,0.62,0),0)
	return holder

func _isolate(scene:Node,keep:Array,tint:Dictionary={}):
	for mi in scene.find_children("*","MeshInstance3D",true,false):
		var src:Mesh=mi.mesh;var out=ArrayMesh.new()
		for s in src.get_surface_count():
			var m=src.surface_get_material(s)
			if m!=null and m.resource_name in keep:
				if tint.has(m.resource_name): # same damping the game applies when it reuses this ore (settlement_stream.gd)
					var t:Array=tint[m.resource_name];m=m.duplicate();m.albedo_color=Color(t[0],t[1],t[2]);m.roughness=t[3]
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,src.surface_get_arrays(s));out.surface_set_material(out.get_surface_count()-1,m)
		mi.mesh=out

func _multiply(scene:Node,rgb:Array):
	for mi in scene.find_children("*","MeshInstance3D",true,false):
		if mi.mesh==null:continue
		for s in mi.mesh.get_surface_count():
			var m=mi.mesh.surface_get_material(s)
			if m==null:continue
			m=m.duplicate()
			if "albedo_color" in m:
				var c:Color=m.albedo_color
				m.albedo_color=Color(c.r*float(rgb[0]),c.g*float(rgb[1]),c.b*float(rgb[2]),c.a)
			mi.mesh.surface_set_material(s,m)

func render(id:String)->Image:
	for c in stage.get_children():c.free()
	var item=build(id);stage.add_child(item)
	item.rotation_degrees.y=float(ITEMS[id].get("yaw",-35.0))
	var pitch=deg_to_rad(PITCH)
	camera.global_transform=Transform3D(Basis(),Vector3(0,sin(pitch),cos(pitch))*20.0).looking_at(Vector3.ZERO,Vector3.UP)
	var r=_projected_rect(item)
	camera.global_position+=camera.global_basis.x*r.get_center().x+camera.global_basis.y*r.get_center().y
	camera.size=maxf(r.size.x,r.size.y)/FILL
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img:Image=viewport.get_texture().get_image();img.convert(Image.FORMAT_RGBA8)
	img=outline(img)
	img.resize(OUT,OUT,Image.INTERPOLATE_LANCZOS)
	return img

func _projected_rect(item:Node3D)->Rect2:
	var inv=camera.global_transform.affine_inverse();var lo=Vector2(INF,INF);var hi=-lo
	for mi in item.find_children("*","MeshInstance3D",true,false):
		var xf=inv*mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p=xf*v;lo=lo.min(Vector2(p.x,p.y));hi=hi.max(Vector2(p.x,p.y))
	return Rect2(lo,hi-lo)

# Thin dark outline: separable max-filter dilation of alpha, composited under the render.
func outline(img:Image)->Image:
	var w=img.get_width();var h=img.get_height();var src=img.get_data()
	var a=PackedByteArray();a.resize(w*h)
	for i in w*h:a[i]=src[i*4+3]
	var t=PackedByteArray();t.resize(w*h)
	for y in h:
		for x in w:
			var m=0
			for k in range(maxi(0,x-OUTLINE_PX),mini(w,x+OUTLINE_PX+1)):m=maxi(m,a[y*w+k])
			t[y*w+x]=m
	var d=PackedByteArray();d.resize(w*h)
	for x in w:
		for y in h:
			var m=0
			for k in range(maxi(0,y-OUTLINE_PX),mini(h,y+OUTLINE_PX+1)):m=maxi(m,t[k*w+x])
			d[y*w+x]=m
	var o=PackedByteArray();o.resize(w*h*4)
	var oc=[int(OUTLINE_COLOR.r8),int(OUTLINE_COLOR.g8),int(OUTLINE_COLOR.b8)]
	for i in w*h:
		var sa=src[i*4+3]/255.0;var oa=d[i]/255.0*0.92
		var outa=sa+oa*(1.0-sa)
		o[i*4+3]=int(round(outa*255.0))
		for c in 3:
			o[i*4+c]=0 if outa<=0.0 else int(round((src[i*4+c]*sa+oc[c]*oa*(1.0-sa))/outa))
	return Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,o)
