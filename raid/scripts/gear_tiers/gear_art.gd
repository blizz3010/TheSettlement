extends RefCounted
## Per-item-id art lookup for tiered gear (TASKS item 22, gear art waves; E0 pilot =
## gear_helmet_t3 "Warden Helm" + gear_body_armor_t3 "Bulwark Carrier"; E1-A = gear_helmet_t1
## "Shell Cap" + gear_body_armor_t1 "Padded Vest"; E1-1 = gear_helmet_t2 "Riveted Helm" + gear_body_armor_t2
## "Scrapplate Vest", plus the T1 / T3 winding + fit fixes; E1-2 = gear_helmet_t4 "Crestline Helm" +
## gear_body_armor_t4 "Ridgeline Composite" and the four visors gear_visor_t1..t4).
## E2 = headset, face cover, tactical rig and backpack for T1-T4 (16 pieces, Artie's gear_e2 handoff), with the
## e2_shown default show rule (rig / pack over the same-tier vest; head pieces not under another tier's helmet).
## E3 = jacket, pants, gloves and boots for T1-T4 (16 pieces, Artie's gear_e3 handoff): clothing, always shown, worn
## over the default outfit (the shirt / pants / boots stay on underneath, everywhere) and under E1 / E2. On the select
## stage an E3 piece covers its procedural clothing-slot garment, so the default piece comes back under it.
## Each entry points at a skinned .gltf built by tools/blender_midstyle/build_gear_e0.py / _e1*.py on the
## Appearance-Proof rig (same bone names/rest pose as models/Appearance-Proof.glb), with an
## explicit LOD1 mesh (~40%) for the Psy mannequin, and an optional rendered icon.
## Ids without an entry fall back to the PR A primitive placeholder (build) or to the caller's
## tier chip/badge (icon). Waves E1-E3 only add rows here; no pinned file changes.
const Defs = preload("res://raid/scripts/gear_tiers/gear_defs.gd")
const Placeholder = preload("res://raid/scripts/gear_tiers/gear_placeholder_art.gd")
const State = preload("res://raid/scripts/gear_tiers/gear_locker_state.gd")
const Batch = preload("res://raid/scripts/gear_tiers/gear_batch.gd")

## "covers": garment parts of the select-stage procedural outfit this piece sits over
## (hidden while worn so they don't poke through). "hair": helmet hair - the rig hair shown
## under the piece whatever the character's chosen style (the shell and straps are fitted over
## it; longer styles such as the bob would come through them).
const ART := {
	"gear_helmet_t3": {"scene": "res://raid/assets/gear/t3/gear_helmet_t3.gltf", "mesh": "WardenHelm",
		"icon": "res://raid/assets/trader_icons/gear_helmet_t3.png", "covers": ["helmet"], "hair": "hair_short02_v1", "tri_budget": 12000},
	"gear_body_armor_t3": {"scene": "res://raid/assets/gear/t3/gear_body_armor_t3.gltf", "mesh": "BulwarkCarrier",
		"icon": "res://raid/assets/trader_icons/gear_body_armor_t3.png", "covers": ["jacket_torso"], "tri_budget": 18000},
	"gear_helmet_t1": {"scene": "res://raid/assets/gear/t1/gear_helmet_t1.gltf", "mesh": "ShellCap",
		"icon": "res://raid/assets/trader_icons/gear_helmet_t1.png", "covers": ["helmet"], "hair": "hair_short02_v1", "tri_budget": 9000},
	"gear_body_armor_t1": {"scene": "res://raid/assets/gear/t1/gear_body_armor_t1.gltf", "mesh": "PaddedVest",
		"icon": "res://raid/assets/trader_icons/gear_body_armor_t1.png", "covers": ["jacket_torso"], "tri_budget": 15000},
	"gear_helmet_t2": {"scene": "res://raid/assets/gear/t2/gear_helmet_t2.gltf", "mesh": "RivetedHelm",
		"icon": "res://raid/assets/trader_icons/gear_helmet_t2.png", "covers": ["helmet"], "hair": "hair_short02_v1", "tri_budget": 12000},
	"gear_body_armor_t2": {"scene": "res://raid/assets/gear/t2/gear_body_armor_t2.gltf", "mesh": "ScrapplateVest",
		"icon": "res://raid/assets/trader_icons/gear_body_armor_t2.png", "covers": ["jacket_torso"], "tri_budget": 18000},
	"gear_helmet_t4": {"scene": "res://raid/assets/gear/t4/gear_helmet_t4.gltf", "mesh": "CrestlineHelm",
		"icon": "res://raid/assets/trader_icons/gear_helmet_t4.png", "covers": ["helmet"], "hair": "hair_short02_v1", "tri_budget": 12000},
	"gear_body_armor_t4": {"scene": "res://raid/assets/gear/t4/gear_body_armor_t4.gltf", "mesh": "RidgelineComposite",
		"icon": "res://raid/assets/trader_icons/gear_body_armor_t4.png", "covers": ["jacket_torso"], "tri_budget": 18000},
	# Visors: rigid on the head, each fitted to its own tier's helmet (see visor_shown). Lenses are
	# alpha-blended with a depth pre-pass (glTF BLEND, imported as TRANSPARENCY_ALPHA_DEPTH_PRE_PASS).
	"gear_visor_t1": {"scene": "res://raid/assets/gear/t1/gear_visor_t1.gltf", "mesh": "ClipShade",
		"icon": "res://raid/assets/trader_icons/gear_visor_t1.png", "covers": [], "tri_budget": 4000},
	"gear_visor_t2": {"scene": "res://raid/assets/gear/t2/gear_visor_t2.gltf", "mesh": "PolycarbShield",
		"icon": "res://raid/assets/trader_icons/gear_visor_t2.png", "covers": [], "tri_budget": 4000},
	"gear_visor_t3": {"scene": "res://raid/assets/gear/t3/gear_visor_t3.gltf", "mesh": "SmokedFaceguard",
		"icon": "res://raid/assets/trader_icons/gear_visor_t3.png", "covers": [], "tri_budget": 4000},
	"gear_visor_t4": {"scene": "res://raid/assets/gear/t4/gear_visor_t4.gltf", "mesh": "PrismFaceguard",
		"icon": "res://raid/assets/trader_icons/gear_visor_t4.png", "covers": [], "tri_budget": 4000},
	# E2 (Artie's gear_e2 handoff): headset, face cover, rig, backpack x T1-T4. Head pieces are rigid on the head;
	# rig and pack copy the same-tier vest's weights and are fitted over that vest (see e2_shown for the show rule).
	"gear_headset_t1": {"scene": "res://raid/assets/gear/t1/gear_headset_t1.gltf", "mesh": "EarmuffSet",
		"icon": "res://raid/assets/trader_icons/gear_headset_t1.png", "covers": [], "tri_budget": 6000},
	"gear_face_cover_t1": {"scene": "res://raid/assets/gear/t1/gear_face_cover_t1.gltf", "mesh": "ClothWrap",
		"icon": "res://raid/assets/trader_icons/gear_face_cover_t1.png", "covers": [], "tri_budget": 4000},
	"gear_tactical_rig_t1": {"scene": "res://raid/assets/gear/t1/gear_tactical_rig_t1.gltf", "mesh": "StrapRig",
		"icon": "res://raid/assets/trader_icons/gear_tactical_rig_t1.png", "covers": [], "tri_budget": 14000},
	"gear_backpack_t1": {"scene": "res://raid/assets/gear/t1/gear_backpack_t1.gltf", "mesh": "Satchel",
		"icon": "res://raid/assets/trader_icons/gear_backpack_t1.png", "covers": [], "tri_budget": 16000},
	"gear_headset_t2": {"scene": "res://raid/assets/gear/t2/gear_headset_t2.gltf", "mesh": "RelayCans",
		"icon": "res://raid/assets/trader_icons/gear_headset_t2.png", "covers": [], "tri_budget": 6000},
	"gear_face_cover_t2": {"scene": "res://raid/assets/gear/t2/gear_face_cover_t2.gltf", "mesh": "FilterMask",
		"icon": "res://raid/assets/trader_icons/gear_face_cover_t2.png", "covers": [], "tri_budget": 4000},
	"gear_tactical_rig_t2": {"scene": "res://raid/assets/gear/t2/gear_tactical_rig_t2.gltf", "mesh": "PouchRig",
		"icon": "res://raid/assets/trader_icons/gear_tactical_rig_t2.png", "covers": [], "tri_budget": 14000},
	"gear_backpack_t2": {"scene": "res://raid/assets/gear/t2/gear_backpack_t2.gltf", "mesh": "FieldPack",
		"icon": "res://raid/assets/trader_icons/gear_backpack_t2.png", "covers": [], "tri_budget": 16000},
	"gear_headset_t3": {"scene": "res://raid/assets/gear/t3/gear_headset_t3.gltf", "mesh": "SignalHearingSet",
		"icon": "res://raid/assets/trader_icons/gear_headset_t3.png", "covers": [], "tri_budget": 6000},
	"gear_face_cover_t3": {"scene": "res://raid/assets/gear/t3/gear_face_cover_t3.gltf", "mesh": "RespiratorHalfMask",
		"icon": "res://raid/assets/trader_icons/gear_face_cover_t3.png", "covers": [], "tri_budget": 4000},
	"gear_tactical_rig_t3": {"scene": "res://raid/assets/gear/t3/gear_tactical_rig_t3.gltf", "mesh": "AssaultRig",
		"icon": "res://raid/assets/trader_icons/gear_tactical_rig_t3.png", "covers": [], "tri_budget": 14000},
	"gear_backpack_t3": {"scene": "res://raid/assets/gear/t3/gear_backpack_t3.gltf", "mesh": "HaulerPack",
		"icon": "res://raid/assets/trader_icons/gear_backpack_t3.png", "covers": [], "tri_budget": 16000},
	"gear_headset_t4": {"scene": "res://raid/assets/gear/t4/gear_headset_t4.gltf", "mesh": "EcholineSet",
		"icon": "res://raid/assets/trader_icons/gear_headset_t4.png", "covers": [], "tri_budget": 6000},
	"gear_face_cover_t4": {"scene": "res://raid/assets/gear/t4/gear_face_cover_t4.gltf", "mesh": "SealedRespirator",
		"icon": "res://raid/assets/trader_icons/gear_face_cover_t4.png", "covers": [], "tri_budget": 4000},
	"gear_tactical_rig_t4": {"scene": "res://raid/assets/gear/t4/gear_tactical_rig_t4.gltf", "mesh": "ModularRig",
		"icon": "res://raid/assets/trader_icons/gear_tactical_rig_t4.png", "covers": [], "tri_budget": 14000},
	"gear_backpack_t4": {"scene": "res://raid/assets/gear/t4/gear_backpack_t4.gltf", "mesh": "ExpeditionFrame",
		"icon": "res://raid/assets/trader_icons/gear_backpack_t4.png", "covers": [], "tri_budget": 16000},
	# E3 (Artie's gear_e3 handoff): jacket, pants, gloves, boots x T1-T4, skinned to the whole body (no show rule:
	# clothing is always drawn). "covers" = the select stage's procedural garment for the same clothing slot.
	# tri_budget = gear_tiers_plan.md 7b upper bound (jacket 8-14k, pants 6-10k, gloves 3-5k, boots 4-8k per pair).
	"gear_jacket_t1": {"scene": "res://raid/assets/gear/t1/gear_jacket_t1.gltf", "mesh": "WorkJacket",
		"icon": "res://raid/assets/trader_icons/gear_jacket_t1.png", "covers": ["jacket"], "tri_budget": 14000},
	"gear_pants_t1": {"scene": "res://raid/assets/gear/t1/gear_pants_t1.gltf", "mesh": "WorkTrousers",
		"icon": "res://raid/assets/trader_icons/gear_pants_t1.png", "covers": ["pants"], "tri_budget": 10000},
	"gear_gloves_t1": {"scene": "res://raid/assets/gear/t1/gear_gloves_t1.gltf", "mesh": "KnitGloves",
		"icon": "res://raid/assets/trader_icons/gear_gloves_t1.png", "covers": ["gloves"], "tri_budget": 5000},
	"gear_boots_t1": {"scene": "res://raid/assets/gear/t1/gear_boots_t1.gltf", "mesh": "TrailBoots",
		"icon": "res://raid/assets/trader_icons/gear_boots_t1.png", "covers": ["boots"], "tri_budget": 8000},
	"gear_jacket_t2": {"scene": "res://raid/assets/gear/t2/gear_jacket_t2.gltf", "mesh": "LinedJacket",
		"icon": "res://raid/assets/trader_icons/gear_jacket_t2.png", "covers": ["jacket"], "tri_budget": 14000},
	"gear_pants_t2": {"scene": "res://raid/assets/gear/t2/gear_pants_t2.gltf", "mesh": "ReinforcedTrousers",
		"icon": "res://raid/assets/trader_icons/gear_pants_t2.png", "covers": ["pants"], "tri_budget": 10000},
	"gear_gloves_t2": {"scene": "res://raid/assets/gear/t2/gear_gloves_t2.gltf", "mesh": "LeatherGloves",
		"icon": "res://raid/assets/trader_icons/gear_gloves_t2.png", "covers": ["gloves"], "tri_budget": 5000},
	"gear_boots_t2": {"scene": "res://raid/assets/gear/t2/gear_boots_t2.gltf", "mesh": "HobnailBoots",
		"icon": "res://raid/assets/trader_icons/gear_boots_t2.png", "covers": ["boots"], "tri_budget": 8000},
	"gear_jacket_t3": {"scene": "res://raid/assets/gear/t3/gear_jacket_t3.gltf", "mesh": "RipstopShell",
		"icon": "res://raid/assets/trader_icons/gear_jacket_t3.png", "covers": ["jacket"], "tri_budget": 14000},
	"gear_pants_t3": {"scene": "res://raid/assets/gear/t3/gear_pants_t3.gltf", "mesh": "RipstopTrousers",
		"icon": "res://raid/assets/trader_icons/gear_pants_t3.png", "covers": ["pants"], "tri_budget": 10000},
	"gear_gloves_t3": {"scene": "res://raid/assets/gear/t3/gear_gloves_t3.gltf", "mesh": "InsulatedGloves",
		"icon": "res://raid/assets/trader_icons/gear_gloves_t3.png", "covers": ["gloves"], "tri_budget": 5000},
	"gear_boots_t3": {"scene": "res://raid/assets/gear/t3/gear_boots_t3.gltf", "mesh": "DropBoots",
		"icon": "res://raid/assets/trader_icons/gear_boots_t3.png", "covers": ["boots"], "tri_budget": 8000},
	"gear_jacket_t4": {"scene": "res://raid/assets/gear/t4/gear_jacket_t4.gltf", "mesh": "StormweaveShell",
		"icon": "res://raid/assets/trader_icons/gear_jacket_t4.png", "covers": ["jacket"], "tri_budget": 14000},
	"gear_pants_t4": {"scene": "res://raid/assets/gear/t4/gear_pants_t4.gltf", "mesh": "StormweaveTrousers",
		"icon": "res://raid/assets/trader_icons/gear_pants_t4.png", "covers": ["pants"], "tri_budget": 10000},
	"gear_gloves_t4": {"scene": "res://raid/assets/gear/t4/gear_gloves_t4.gltf", "mesh": "ShockproofGauntlets",
		"icon": "res://raid/assets/trader_icons/gear_gloves_t4.png", "covers": ["gloves"], "tri_budget": 5000},
	"gear_boots_t4": {"scene": "res://raid/assets/gear/t4/gear_boots_t4.gltf", "mesh": "ShockstepBoots",
		"icon": "res://raid/assets/trader_icons/gear_boots_t4.png", "covers": ["boots"], "tri_budget": 8000},
}
const LOD1_SUFFIX := "_LOD1"
static var _icons := {}

static func has_art(def_id: String) -> bool:
	return ART.has(def_id) and ResourceLoader.exists(str(ART[def_id].scene))

static func ids() -> Array:
	return ART.keys()

static func scene_path(def_id: String) -> String:
	return str(ART[def_id].scene) if ART.has(def_id) else ""

static func covers(def_id: String) -> Array:
	return ART[def_id].get("covers", []) if ART.has(def_id) else []

## Helmet hair for a worn piece ("" when the piece leaves the hair alone).
static func helmet_hair(def_id: String) -> String:
	return str(ART[def_id].get("hair", "")) if ART.has(def_id) else ""

## Helmet hair for a whole loadout (first piece that sets one), or "".
static func hair_for(worn_ids: Array) -> String:
	for id in worn_ids:
		var h := helmet_hair(str(id))
		if h != "": return h
	return ""

## Rendered icon, or null (callers keep their tier chip / badge).
static func icon(def_id: String) -> Texture2D:
	if not ART.has(def_id): return null
	if _icons.has(def_id): return _icons[def_id]
	var path := str(ART[def_id].get("icon", ""))
	var tex: Texture2D = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	_icons[def_id] = tex
	return tex

## Stand-alone model: the art scene (own skeleton, rest pose) with only the requested LOD
## visible, or the PR A placeholder for ids without art. Null for unknown ids.
static func build(def_id: String, lod: int = 0) -> Node3D:
	if not has_art(def_id): return Placeholder.build(def_id)
	var packed := load(scene_path(def_id)) as PackedScene
	if packed == null: return Placeholder.build(def_id)
	var root := packed.instantiate() as Node3D
	root.name = def_id
	root.set_meta("gear_art", true)
	root.set_meta("lod", lod)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		mi.visible = str(mi.name).ends_with(LOD1_SUFFIX) == (lod == 1)
	return root

## Binds the item's mesh (LOD0 or LOD1) to a character Skeleton3D with the Appearance-Proof
## bone names, so it deforms with that character. Returns the MeshInstance3D (child of the
## skeleton, named "GearArt_<id>"), or null when the id has no art (no placeholder is
## attached to characters: the primitive stand-ins are for icons/benches only).
static func attach(skeleton: Skeleton3D, def_id: String, lod: int = 0) -> MeshInstance3D:
	if skeleton == null or not has_art(def_id): return null
	detach(skeleton, def_id)
	var packed := load(scene_path(def_id)) as PackedScene
	if packed == null: return null
	var inst := packed.instantiate()
	var want := str(ART[def_id].mesh) + (LOD1_SUFFIX if lod == 1 else "")
	var src := inst.find_child(want, true, false) as MeshInstance3D
	if src == null:
		inst.free(); return null
	var mi := MeshInstance3D.new()
	mi.name = "GearArt_" + def_id
	mi.mesh = src.mesh
	mi.skin = src.skin
	mi.set_meta("gear_art_id", def_id)
	mi.set_meta("lod", lod)
	inst.free()
	skeleton.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi

static func detach(skeleton: Skeleton3D, def_id: String) -> void:
	if skeleton == null: return
	var old := skeleton.get_node_or_null("GearArt_" + def_id)
	if old != null:
		skeleton.remove_child(old); old.queue_free()

static func detach_all(skeleton: Skeleton3D) -> void:
	if skeleton == null: return
	for c in skeleton.get_children():
		if c.has_meta("gear_art_id") or c.has_meta("gear_shadow_proxy"):
			skeleton.remove_child(c); c.queue_free()

## Visor show rule (E1-2 default): every visor is fitted to its own tier's helmet, so a visor is drawn
## only while a helmet of the SAME tier (with art) is worn. With no helmet, or another tier's helmet,
## it is hidden; this is visual only, the visor's stats still apply. Non-visor ids always pass.
static func visor_shown(def_id: String, worn_ids: Array) -> bool:
	if not def_id.begins_with("gear_visor_t"): return true
	var helm := "gear_helmet_t" + def_id.right(1)
	for id in worn_ids:
		if str(id) == helm: return has_art(helm)
	return false

## E2 show rule (default, visual only; stats always apply), same idea as the visor rule. Each E2 piece is fitted
## to its own tier's kit, so:
## - rig / backpack tN: drawn only over the SAME-tier vest (with art). They copy that vest's weights and float
##   1-2 cm off the shirt without it, and other tiers' vests have other shapes.
## - face cover tN: hidden under a helmet of ANOTHER tier (no helmet, or the same tier, shows it).
## - headset tN: hidden under another tier's helmet, or next to a shown face cover of another tier (the cups
##   are placed around their own tier's helmet rim, visor flange and face cover).
## Non-E2 ids always pass (E3 clothing has no show rule: it is always drawn, under E1 / E2).
const E2_SLOTS := ["headset", "face_cover", "tactical_rig", "backpack"]

## E3 clothing slots (Defs.CLOTHING_SLOTS); "" for any other id.
static func e3_slot(def_id: String) -> String:
	for s in Defs.CLOTHING_SLOTS:
		if def_id.begins_with("gear_" + s + "_t"): return s
	return ""

static func e2_slot(def_id: String) -> String:
	for s in E2_SLOTS:
		if def_id.begins_with("gear_" + s + "_t"): return s
	return ""

static func _worn_tier(worn_ids: Array, slot: String) -> int:
	for id in worn_ids:
		var s := str(id)
		if s.begins_with("gear_" + slot + "_t") and has_art(s): return int(s.right(1))
	return 0

static func e2_shown(def_id: String, worn_ids: Array) -> bool:
	var slot := e2_slot(def_id)
	if slot == "": return true
	var tier := int(def_id.right(1))
	if slot == "tactical_rig" or slot == "backpack":
		return _worn_tier(worn_ids, "body_armor") == tier
	var helm := _worn_tier(worn_ids, "helmet")
	if helm != 0 and helm != tier: return false
	if slot == "headset":
		var fc := _worn_tier(worn_ids, "face_cover")
		if fc != 0 and fc != tier and e2_shown("gear_face_cover_t%d" % fc, worn_ids): return false
	return true

## Shadow budget (road/perf phase R0): a piece that only adds small or hidden surface on top of another layer
## doesn't cast its own shadow; the silhouette is the same because the layer under / around it still casts. Every
## directional shadow cascade redraws every skinned surface, so a no-cast piece costs 1 pass instead of 5.
## Gloves and the visor lens are small, the headset cups / face cover sit inside the helmet and head shadow, the rig
## straps lie on the vest; the default shirt / pants / boots under an E3 jacket / pants / boots are fully covered.
const NO_SHADOW_SLOTS := ["visor", "headset", "face_cover", "tactical_rig", "gloves"]
const OUTFIT_UNDER := {"shirt": "jacket", "pants": "pants", "boots": "boots"}

static func slot_of(def_id: String) -> String:
	var r := def_id.trim_prefix("gear_")
	var i := r.rfind("_t")
	return r.substr(0, i) if i > 0 else ""

static func casts_shadow(def_id: String) -> bool:
	return not slot_of(def_id) in NO_SHADOW_SLOTS

## Default-outfit piece ("shirt" / "pants" / "boots") that casts a shadow given the worn ids.
static func outfit_casts_shadow(piece: String, worn_ids: Array) -> bool:
	if not OUTFIT_UNDER.has(piece): return true
	for id in worn_ids:
		if slot_of(str(id)) == OUTFIT_UNDER[piece] and has_art(str(id)): return false
	return true

## Applies (budget) or lifts (not budget) the shadow rule on what is attached to the skeleton right now.
static func apply_shadow_budget(skeleton: Skeleton3D, worn_ids: Array, budget: bool = true) -> void:
	if skeleton == null: return
	for c in skeleton.get_children():
		var mi := c as MeshInstance3D
		if mi == null: continue
		if mi.has_meta("gear_art_id"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (not budget or casts_shadow(str(mi.get_meta("gear_art_id")))) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif mi.has_meta("outfit_piece"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (not budget or outfit_casts_shadow(str(mi.get_meta("outfit_piece")), worn_ids)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Shows exactly the worn pieces that have art (LOD as given; visors per visor_shown), one MeshInstance3D per piece.
## `budget` applies the shadow budget above (false = every piece casts, as before R0). Returns the attached ids.
static func show_worn(skeleton: Skeleton3D, worn_ids: Array, lod: int = 0, budget: bool = true) -> Array:
	detach_all(skeleton)
	var shown := []
	for id in worn_ids:
		if not visor_shown(str(id), worn_ids) or not e2_shown(str(id), worn_ids): continue
		if attach(skeleton, str(id), lod) != null: shown.append(str(id))
	apply_shadow_budget(skeleton, worn_ids, budget)
	return shown

static var _src := {}

static func _source(def_id: String, lod: int) -> Dictionary:
	var key := "%s@%d" % [def_id, lod]
	if _src.has(key): return _src[key]
	var out := {}
	if has_art(def_id):
		var packed := load(scene_path(def_id)) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			var src := inst.find_child(str(ART[def_id].mesh) + (LOD1_SUFFIX if lod == 1 else ""), true, false) as MeshInstance3D
			if src != null: out = {"mesh": src.mesh, "skin": src.skin}
			inst.free()
	_src[key] = out
	return out

## The raid avatar's draw-budgeted form of show_worn: the same per-piece colour nodes (so ids, LOD, fit and the
## default-outfit rules are unchanged), but no piece casts a shadow itself. One extra node "GearShadowProxy" casts for
## all of them: the casting pieces' LOD1 meshes merged into one skinned surface (gear_batch.gd), SHADOWS_ONLY. Per rig
## that is 4 shadow draws and ~40% of the casting triangles per cascade instead of ~25 draws and 100%. Returns the
## shown ids.
static func show_worn_fast(skeleton: Skeleton3D, worn_ids: Array, lod: int = 0) -> Array:
	var shown := show_worn(skeleton, worn_ids, lod, true)
	if skeleton == null: return shown
	var srcs := []
	for c in skeleton.get_children():
		if not c.has_meta("gear_art_id"): continue
		var id := str(c.get_meta("gear_art_id"))
		if casts_shadow(id):
			var m := _source(id, 1)
			if m.is_empty(): continue	# no LOD1 mesh to proxy: this piece keeps casting itself
			srcs.append({"id": id, "mesh": m.mesh, "skin": m.skin})
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ids := srcs.map(func(x): return x.id)
	var built := Batch.shadow_proxy(srcs, ",".join(ids))
	if built.mesh != null:
		var px := MeshInstance3D.new()
		px.name = "GearShadowProxy"
		px.mesh = built.mesh
		px.skin = built.skin
		px.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		px.set_meta("gear_shadow_proxy", true)
		px.set_meta("gear_art_ids", ids)
		skeleton.add_child(px)
		px.skeleton = NodePath("..")
	return shown

## Garment parts hidden by the worn pieces (union of "covers").
static func covered(worn_ids: Array) -> Array:
	var out := []
	for id in worn_ids:
		for c in covers(str(id)):
			if not c in out: out.append(c)
	return out

## Worn tiered ids from the gear locker sidecar WITHOUT creating it (the select screen must
## not write files). Empty when there is no locker or it is unreadable.
static func worn_from_locker(path: String = "user://gear_locker.json") -> Array:
	if not FileAccess.file_exists(path): return []
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK: return []
	var state = State.new()
	if not state.restore(json.data): return []
	var out := []
	for iid in state.equipped_ids(): out.append(str(state.owned[iid].def))
	return out
