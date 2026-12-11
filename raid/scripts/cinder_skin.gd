extends RefCounted
## Cinder Basin skin for the R1 road kit: material-swap, no mesh change. Swaps the textures of the Relay Ridge road materials
## (matched by the material's resource_name / the texture file name) for the Cinder variants. Source materials are never edited;
## a duplicate per source material is cached, and applied through surface *override* materials, so Relay Ridge pieces that
## share the same imported meshes stay untouched.
##   var Skin = preload("res://.../cinder_skin.gd")
##   Skin.apply(roads_root)                      # every MeshInstance3D below (road chunks, P1 / P2 / P3 pieces)
##   Skin.skin_material(mat)                     # one material (e.g. for road_wild.kit_materials())
## Texture table: cinder_material_map.json (same content as TEXTURES below).
static var skin_dir := "res://assets/city_road_kit/textures/"   # where the ct_*_cinder_* files live
# original file basename -> cinder basename (normal / ORM only where the Cinder set has its own; concrete keeps the original ORM + normal)
const TEXTURES := {
	"ct_asphalt_base": "ct_asphalt_cinder_base", "ct_asphalt_orm": "ct_asphalt_cinder_orm", "ct_asphalt_normal": "ct_asphalt_cinder_normal",
	"ct_dirt_relay_base": "ct_dirt_cinder_base", "ct_dirt_relay_orm": "ct_dirt_cinder_orm", "ct_dirt_relay_normal": "ct_dirt_cinder_normal",
	"ct_gravel_base": "ct_gravel_cinder_base", "ct_gravel_orm": "ct_gravel_cinder_orm", "ct_gravel_normal": "ct_gravel_cinder_normal",
	"ct_verge_grass_base": "ct_verge_grass_cinder_base", "ct_verge_grass_orm": "ct_verge_grass_cinder_orm", "ct_verge_grass_normal": "ct_verge_grass_cinder_normal",
	"ct_roadmark_base": "ct_roadmark_cinder_base", "ct_grass_cards_base": "ct_grass_cards_cinder_base", "ct_edge_crumble_base": "ct_edge_crumble_cinder_base",
	"ct_concrete_base": "ct_concrete_cinder_base",
}
## cinder-thin pass: the Cinder road / verge ORMs carry no metal (blue <= 29/255, p99 <= 12) and an even roughness, so the skinned
## material drops the metallic and roughness maps (metallic 0, roughness = the map's mean): two of the three ORM fetches per
## fragment (6-72 CPU ms per ground view on llvmpipe). AO stays mapped. Keyed by the Cinder ORM file swapped in.
const FLAT_ORM := {"ct_asphalt_cinder_orm": 0.87, "ct_dirt_cinder_orm": 0.92, "ct_gravel_cinder_orm": 0.85, "ct_verge_grass_cinder_orm": 0.93}
static var flat_orm := true
const SLOTS := ["albedo_texture", "normal_texture", "orm_texture", "roughness_texture", "metallic_texture", "ao_texture", "emission_texture", "detail_albedo"]
static var _cache := {}
static var _tex := {}
static var enabled_concrete := true      # CT_Concrete is shared with kerbs / barriers in the city kit: set false to leave it alone
static func _load(base: String) -> Texture2D:
	if not _tex.has(base):
		var p := skin_dir + base
		var t: Texture2D = null
		for ext in [".jpg", ".png"]:
			if ResourceLoader.exists(p + ext): t = load(p + ext); break
		_tex[base] = t
	return _tex[base]
static func skin_material(mat: Material) -> Material:
	if not (mat is BaseMaterial3D): return mat
	if mat.has_meta("cinder_skin"): return mat
	if not enabled_concrete and mat.resource_name == "CT_Concrete": return mat
	var key := mat.get_instance_id()
	if _cache.has(key): return _cache[key]
	var out := mat.duplicate() as BaseMaterial3D; var changed := 0
	for slot in SLOTS:
		var t = mat.get(slot)
		if t is Texture2D and (t as Texture2D).resource_path != "":
			var base := (t as Texture2D).resource_path.get_file().get_basename()
			if TEXTURES.has(base):
				var nt := _load(TEXTURES[base])
				if nt != null: out.set(slot, nt); changed += 1
	var orm := out.roughness_texture.resource_path.get_file().get_basename() if out.roughness_texture != null else ""
	if flat_orm and FLAT_ORM.has(orm):
		out.metallic_texture = null; out.metallic = 0.0
		out.roughness_texture = null; out.roughness = FLAT_ORM[orm]
		out.set_meta("flat_orm", true)
	out.set_meta("cinder_skin", true)
	_cache[key] = out if changed > 0 else mat
	return _cache[key]
static func apply(root: Node) -> int:
	var n := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null: continue
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			if src == null: continue
			var sk := skin_material(src)
			if sk != src: m.set_surface_override_material(s, sk); n += 1
	return n
