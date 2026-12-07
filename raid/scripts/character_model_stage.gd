extends "res://scripts/character_profiles/selection_stage.gd"
## Item 15b fix: the select-screen preview shows the REAL character model.
##
## Root cause of the broken model: the pinned stage inherits the inventory's
## provisional procedural box mannequin (clothing_preview.gd, ~2.0 m tall) and
## grafts a slice of the creator rig's head onto it (inventory_character_head.gd:
## raw vertices above y=1.30 of the 1.55 m skinned Appearance-Proof rig, rescaled
## by a hand-tuned FIT x1.2 +0.12 m). Two bodies with different proportions and
## origins meet at a cylinder neck: the head sits ~6 cm in front of the neck, the
## cut ring floats on the neck stub, and the box body is tinted with the rig's
## technical-neutral albedo so it reads as flat white blocks.
##
## This stage instead instances the whole Appearance-Proof rig (skeleton + skin
## intact, rest pose, meter scale, unscaled) and applies the saved appearance the
## same way the creator preview does. Equipped garments keep the shipped
## procedural design and per-slot fabric materials but are rebuilt along the
## rig's own bone landmarks, so they sit on this body instead of the mannequin.
## Pinned files are untouched; this is opt-in via the select-panel adapter.
const SOURCE="res://models/Appearance-Proof.glb"
const AppearanceDraft=preload("res://scripts/character_preview/creator_draft.gd")
const GearArt=preload("res://raid/scripts/gear_tiers/gear_art.gd")
const GearDefs=preload("res://raid/scripts/gear_tiers/gear_defs.gd")
const DefaultOutfit=preload("res://raid/scripts/outfit/default_outfit.gd")
const HAIR_NAMES=["hair_short02_v1","hair_bob01_v1"]
const BROW_NAMES=["brow_009_v1","brow_001_v1"]
const EYE_NAMES=["eye_brown_v1","eye_blue_v1"]
const FRAME_DISTANCE=3.8
var rig:Node3D
var skeleton:Skeleton3D
var rig_meshes:Dictionary={}
var landmarks:Dictionary={}
var model_bounds:=AABB()
var model_ok:=false

func _ready():
	super._ready()
	# Retire the provisional mannequin body; keep the garment holders.
	for node in stage.get_children():
		if node is MeshInstance3D:node.hide()
	_load_rig()
	if model_ok:
		_rebuild_garments()
		_add_fill_light()
		# Default outfit (shirt / pants / boots) under everything; a piece steps aside for an
		# equipped clothing-slot garment (see _apply_default_outfit).
		DefaultOutfit.dress(skeleton,DefaultOutfit.ORDER,0,null)
		_apply_default_outfit()
		# Gear art E0: worn tiered pieces with real art, skinned to this rig (read-only peek at the locker).
		show_gear(GearArt.worn_from_locker())
	set_angle(angle)

func _load_rig():
	var packed=load(SOURCE) as PackedScene
	if packed==null:return
	var raw=packed.instantiate()
	if not raw is Node3D:
		if raw!=null:raw.free()
		return
	rig=raw;rig.name="SelectedCharacterModel";stage.add_child(rig)
	skeleton=rig.find_child("Skeleton3D",true,false) as Skeleton3D
	for mesh in rig.find_children("*","MeshInstance3D",true,false):rig_meshes[str(mesh.name)]=mesh
	for name in ["ProofBody"]+HAIR_NAMES+BROW_NAMES+EYE_NAMES:
		if not rig_meshes.has(name):return
	if skeleton==null or rig_meshes.ProofBody.find_blend_shape_by_name("probe_cheek_volume_v1")<0:return
	for bone in ["pelvis","spine_03","neck_01","head","upperarm_l","lowerarm_l","hand_l","upperarm_r","lowerarm_r","hand_r","thigh_l","calf_l","foot_l","ball_l","thigh_r","calf_r","foot_r","ball_r"]:
		var index=skeleton.find_bone(bone)
		if index<0:return
		landmarks[bone]=skeleton.get_bone_global_rest(index).origin
	var body:MeshInstance3D=rig_meshes.ProofBody
	model_bounds=body.get_aabb()
	model_ok=true

func _add_fill_light():
	# The shipped key (1.8) + ambient (.65) were tuned for dark box garments; on the
	# rig's light technical-neutral skin they clip to flat white, hiding the form.
	for node in stage.get_children():
		if node is DirectionalLight3D:node.light_energy=1.25
		if node is WorldEnvironment:node.environment.ambient_light_energy=.5
	var fill=DirectionalLight3D.new();fill.name="SelectFill"
	fill.rotation_degrees=Vector3(-5,150,0);fill.light_color=Color("9fb9c5");fill.light_energy=.35
	stage.add_child(fill)

func _clear(holder:Node3D):
	for child in holder.get_children():holder.remove_child(child);child.queue_free()

func _rebuild_garments():
	var L=landmarks
	var dark=make_material(Color("252a28"));var metal=make_material(Color("7c796b"));metal.metallic=.65
	var hip_y=L.pelvis.y;var shoulder_y=L.upperarm_l.y;var neck_y=L.neck_01.y
	var torso_top=lerpf(shoulder_y,neck_y,.45)
	var torso_bottom=hip_y-.03
	var torso_mid=(torso_top+torso_bottom)*.5
	var torso_w=absf(L.upperarm_l.x)*2.0+.04
	var torso_d=.24
	var torso_z=.03
	# Jacket: body, zipper, collar, chest pockets, two-segment sleeves following the arm bones.
	var jacket:Node3D=garments.jacket;_clear(jacket)
	part(jacket,"Fabric jacket body",Vector3(0,torso_mid,torso_z),Vector3(torso_w,torso_top-torso_bottom,torso_d),fabrics.jacket)
	part(jacket,"Fixed zipper",Vector3(0,torso_mid,torso_z+torso_d*.5+.004),Vector3(.010,(torso_top-torso_bottom)*.9,.010),metal)
	for side in ["l","r"]:
		var s=1.0 if side=="l" else -1.0
		var shoulder:Vector3=L["upperarm_"+side];var elbow:Vector3=L["lowerarm_"+side];var wrist:Vector3=L["hand_"+side]
		limb(jacket,"Fabric sleeve",shoulder+Vector3(-s*.01,.02,0),elbow,.058,fabrics.jacket)
		limb(jacket,"Fabric sleeve lower",elbow,wrist.lerp(elbow,.12),.050,fabrics.jacket)
		var collar=part(jacket,"Fabric pointed collar",Vector3(s*.05,torso_top-.005,torso_z+.075),Vector3(.09,.08,.03),fabrics.jacket);collar.rotation.z=s*.35
		part(jacket,"Fabric chest patch pocket",Vector3(s*.075,torso_top-.11,torso_z+torso_d*.5+.006),Vector3(.09,.10,.012),fabrics.jacket)
		part(jacket,"Fixed pocket snap",Vector3(s*.075,torso_top-.07,torso_z+torso_d*.5+.014),Vector3(.011,.011,.007),metal)
	# Pants: waistband, buckle, two-segment legs following hip -> knee -> ankle, cargo pockets.
	var pants:Node3D=garments.pants;_clear(pants)
	part(pants,"Fabric waistband",Vector3(0,hip_y+.02,torso_z),Vector3(torso_w-.03,.09,torso_d-.02),fabrics.pants)
	part(pants,"Fabric seat",Vector3(0,hip_y-.10,torso_z-.005),Vector3(torso_w-.02,.29,torso_d-.01),fabrics.pants)
	part(pants,"Fixed belt buckle",Vector3(0,hip_y+.035,torso_z+(torso_d-.02)*.5+.004),Vector3(.03,.024,.010),metal)
	var boots:Node3D=garments.boots;_clear(boots)
	var gloves:Node3D=garments.gloves;_clear(gloves)
	for side in ["l","r"]:
		var s=1.0 if side=="l" else -1.0
		var hip:Vector3=L["thigh_"+side];var knee:Vector3=L["calf_"+side];var ankle:Vector3=L["foot_"+side];var ball:Vector3=L["ball_"+side]
		limb(pants,"Fabric trouser leg",hip+Vector3(0,.02,0),knee,.098,fabrics.pants)
		limb(pants,"Fabric trouser leg lower",knee+Vector3(0,.03,0),ankle+Vector3(0,.13,0),.080,fabrics.pants)
		var thigh_mid=hip.lerp(knee,.45)
		part(pants,"Fabric cargo pocket",thigh_mid+Vector3(s*.085,0,.01),Vector3(.02,.13,.11),fabrics.pants)
		# Boots: shaft round the ankle, toe box along foot -> ball, sole.
		var forward=Vector3(ball.x-ankle.x,0,ball.z-ankle.z)
		var yaw=atan2(forward.x,forward.z)
		var toe_centre=Vector3((ankle.x+ball.x)*.5,.055,(ankle.z+ball.z)*.5+.01)
		part(boots,"Fixed dark boot shaft",Vector3(ankle.x,ankle.y+.07,ankle.z+.005),Vector3(.175,.19,.17),dark)
		var toe=part(boots,"Fixed dark boot toe",toe_centre,Vector3(.12,.11,forward.length()+.11),dark);toe.rotation.y=yaw
		var sole=part(boots,"Fixed sole",Vector3(toe_centre.x,.012,toe_centre.z),Vector3(.13,.024,forward.length()+.13),dark);sole.rotation.y=yaw
		# Gloves: oriented along the forearm at the wrist.
		var wrist:Vector3=L["hand_"+side];var elbow:Vector3=L["lowerarm_"+side]
		var dir=(wrist-elbow).normalized()
		var glove=Node3D.new();glove.name="Glove "+side;gloves.add_child(glove)
		var x=Vector3.UP.cross(dir).normalized()
		if x.length_squared()<.1:x=Vector3.RIGHT
		glove.basis=Basis(x,dir,x.cross(dir).normalized());glove.position=wrist+dir*.055
		part(glove,"Fabric glove palm",Vector3.ZERO,Vector3(.10,.13,.07),fabrics.gloves)
		part(glove,"Fixed dark glove grip",Vector3(0,0,.037),Vector3(.07,.09,.008),dark)
		for finger in range(4):part(glove,"Fabric glove finger",Vector3((finger-1.5)*.022,.10,0),Vector3(.02,.08,.045),fabrics.gloves)
		part(glove,"Fabric glove thumb",Vector3(-s*.055,.01,.02),Vector3(.035,.07,.04),fabrics.gloves)
	# Helmet: refit the shipped visor-helmet asset to this head (head bone + hair envelope).
	var helmet_holder:Node3D=garments.helmet
	var head_bounds:AABB=rig_meshes.hair_short02_v1.get_aabb().merge(_head_box())
	for helmet in helmet_holder.get_children():
		var bounds=AABB();var first=true
		helmet.scale=Vector3.ONE;helmet.position=Vector3.ZERO
		for node in helmet.find_children("*","MeshInstance3D",true,false):
			var box=_relative(node,helmet)*node.get_aabb()
			bounds=box if first else bounds.merge(box);first=false
		if first or bounds.size.x<=0:continue
		var factor=(head_bounds.size.x+.05)/bounds.size.x
		helmet.scale=Vector3.ONE*factor
		var target=Vector3(0,head_bounds.end.y-head_bounds.size.y*.30,head_bounds.get_center().z)
		helmet.position=target-(bounds.position+bounds.size*.5)*factor

func _relative(node:Node3D,root:Node3D)->Transform3D:
	var t=node.transform;var parent=node.get_parent()
	while parent!=root and parent is Node3D:t=parent.transform*t;parent=parent.get_parent()
	return t

func _head_box()->AABB:
	var head:Vector3=landmarks.head
	return AABB(head+Vector3(-.085,-.10,-.09),Vector3(.17,.25,.24))

func set_angle(degrees:float):
	angle=clampf(degrees,-90,90)
	if not is_instance_valid(camera):return
	if not model_ok:
		super.set_angle(degrees);return
	var height=model_bounds.end.y
	var centre_y=height*.5
	var a=deg_to_rad(angle)
	camera.position=Vector3(sin(a)*FRAME_DISTANCE,centre_y+.22,cos(a)*FRAME_DISTANCE)
	camera.look_at(Vector3(0,centre_y,0))
	camera.size=height*1.18
	redraw_preview()

func show_appearance(value:Dictionary)->bool:
	if not model_ok:return super.show_appearance(value)
	if value.is_empty():
		value=AppearanceDraft.new().committed.duplicate(true)
	var validator=AppearanceDraft.new()
	if not validator.valid(value) or value.name!=value.name.strip_edges():
		appearance_result={"ok":false,"reason":"Invalid selected appearance"};return false
	var body:MeshInstance3D=rig_meshes.ProofBody
	body.set_blend_shape_value(body.find_blend_shape_by_name("probe_cheek_volume_v1"),float(value.cheek))
	for name in HAIR_NAMES:
		var mesh:MeshInstance3D=rig_meshes[name]
		mesh.visible=name==value.hair
		for surface in mesh.mesh.get_surface_count():
			var key="original_hair_material_%d"%surface
			if not mesh.has_meta(key):mesh.set_meta(key,mesh.get_active_material(surface))
			var original=mesh.get_meta(key) as StandardMaterial3D
			if original!=null:mesh.set_surface_override_material(surface,AppearanceDraft.tinted_material(original,value))
	for name in BROW_NAMES:rig_meshes[name].visible=name==value.brows
	for name in EYE_NAMES:rig_meshes[name].visible=name==value.eyes
	selected_appearance=value.duplicate(true)
	_apply_helmet_hair()
	appearance_result={"ok":true,"scope":"Full Appearance-Proof rig (skinned, rest pose) with refit procedural garments"}
	redraw_preview()
	return true

# ------------------------------------------------- TASKS item 22, gear art E0: worn tiered gear
const JACKET_TORSO_PARTS:=["Fabric jacket body","Fixed zipper","Fabric pointed collar","Fabric chest patch pocket","Fixed pocket snap"]
var worn_gear:Array=[]

## Shows the worn tiered pieces that have real art (gear_art.gd), bound to this rig's skeleton
## so they follow its pose. Parts of the procedural outfit they cover are hidden. Returns the
## ids actually shown (pieces without art show nothing here, as before).
func show_gear(ids:Array)->Array:
	if not model_ok or skeleton==null:return []
	worn_gear=GearArt.show_worn(skeleton,ids,0)
	_apply_gear_covers()
	_apply_default_outfit()
	_apply_helmet_hair()
	if is_instance_valid(camera):redraw_preview()
	return worn_gear

func _apply_gear_covers():
	var cov:Array=GearArt.covered(worn_gear)
	if garments.has("helmet"):_cover(garments.helmet,cov.has("helmet"))
	# Gear art E3: a tiered jacket / pants / gloves / boots covers that slot's whole procedural garment, so the
	# default outfit piece comes back under it (_apply_default_outfit): the shirt stays on under an E3 jacket here
	# too (body mask 111 like the in-raid avatar), which hides the jacket's armpit-fold sliver at the arm swing.
	for slot in GearDefs.CLOTHING_SLOTS:
		if garments.has(slot):_cover(garments[slot],cov.has(slot))
	if garments.has("jacket"):
		for n in garments.jacket.get_children():
			for prefix in JACKET_TORSO_PARTS:
				if str(n.name).begins_with(prefix):_cover(n,cov.has("jacket_torso"))

## Under a helmet with its own helmet hair (gear_art.gd "hair") the rig shows that hair instead
## of the chosen style (same tint); the chosen style comes back when the helmet comes off.
func _apply_helmet_hair():
	if not model_ok:return
	var want:=GearArt.hair_for(worn_gear)
	if want.is_empty() and not rig_meshes.ProofBody.has_meta("helmet_hair"):return
	var chosen:String=str(selected_appearance.get("hair",""))
	for name in HAIR_NAMES:
		var mesh:MeshInstance3D=rig_meshes[name]
		if not want.is_empty():mesh.visible=name==want
		elif not chosen.is_empty():mesh.visible=name==chosen
	if want.is_empty():rig_meshes.ProofBody.remove_meta("helmet_hair")
	else:rig_meshes.ProofBody.set_meta("helmet_hair",want)

## Hides a garment part under worn gear and gives it back (only if it was showing) when the
## gear comes off, so the outfit's own visibility rules are left alone.
func _cover(node:Node3D,covered:bool):
	if covered and node.visible:node.visible=false;node.set_meta("gear_covered",true)
	elif not covered and node.has_meta("gear_covered"):node.visible=true;node.remove_meta("gear_covered")

func show_equipped(context:Dictionary):
	super.show_equipped(context)
	_apply_gear_covers()
	_apply_default_outfit()

## Default-outfit pieces whose clothing slot (jacket / pants / boots) has no equipped garment.
func default_outfit_pieces()->Array:
	var out:=[]
	for piece in DefaultOutfit.ORDER:
		var slot:String=DefaultOutfit.SLOT[piece]
		if garments.has(slot) and (garments[slot] as Node3D).visible:continue
		out.append(piece)
	return out

func _apply_default_outfit():
	if not model_ok or skeleton==null:return
	DefaultOutfit.show_pieces(skeleton,rig_meshes.ProofBody,default_outfit_pieces())
	if is_instance_valid(camera):redraw_preview()
