extends SceneTree
## Item 12 medium (raid/scripts/item12/item12_medium.gd + mid_kit.gd). Headless fixture with the same
## node paths as the settlement, built by the REAL pinned builders where they are static or
## self-contained (cooking_prep_detail.gd, market_expansion.gd box/sphere, fishing_trader_visuals.gd
## box/rod), plus inn / tailor stand-ins with the cases the pass must leave alone (textured, glowing,
## see-through, paper-thin, Midstyle/P2/Staff branches). Checks: every visible primitive is replaced,
## extents are kept, transforms/names/colliders are untouched, materials are triplanar PBR with the
## original colour, hero shapes, tri budget, per-item and global off switches, idempotence.
const Install = preload("res://raid/scripts/item12/item12_medium.gd")
const Kit = preload("res://raid/scripts/item12/mid_kit.gd")
const Market = preload("res://scripts/market_expansion.gd")
const Fishing = preload("res://scripts/fishing_trader_visuals.gd")
const MARKER := "ITEM12_MEDIUM_TESTS "
var checks := 0
var failures: Array = []
var report := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize(): call_deferred("run")

func node3d(parent: Node, n: String, p := Vector3.ZERO) -> Node3D:
	var x := Node3D.new(); x.name = n; x.position = p; parent.add_child(x); return x

func mi(parent: Node, n: String, mesh: Mesh, mat: Material, p := Vector3.ZERO, s := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.name = n; m.mesh = mesh; m.material_override = mat; m.position = p; m.scale = s; parent.add_child(m); return m

func boxm(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new(); b.size = size; return b

func smat(c: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = Color(c); return m

func build_world() -> Node3D:
	var world := Node3D.new(); world.name = "World"; root.add_child(world)
	# cooking: the real CK03-04 builder
	var dressing := node3d(world, "WestCookingDressing", Vector3(-20, 0, 5))
	load("res://scripts/cooking_prep_detail.gd").apply(dressing)
	# market: the real box/sphere helpers, one solid part per stand
	var market := node3d(world, "MarketExpansion")
	for id in ["DanStand", "AtlasStand", "PsyStand"]:
		var st := node3d(market, id, Vector3(randf() * 10, 0, randf() * 10))
		Market.box(st, "Counter", Vector3(0, 0.5, 0), Vector3(3, 1, 0.8), Market.mat(Color("#aa7647")), true)
		Market.box(st, "Awning", Vector3(0, 2.6, 0.4), Vector3(3.4, 0.08, 1.6), Market.mat(Color("#526f72")))
		Market.box(st, "BronzeTrim", Vector3(0, 1.02, 0.41), Vector3(3, 0.04, 0.03), Market.mat(Color("#8a6a3a"), 0.8))
		Market.sphere(st, Vector3(1, 1.2, 0), Vector3(0.2, 0.2, 0.2), Market.mat(Color("#c79a52")))
		var sign := Label3D.new(); sign.name = "Sign"; sign.text = id; st.add_child(sign)
	# fishing: the real static box / rod helpers + bobbers as built in install()
	var fctl := node3d(world, "FishingTraderVisualController")
	var fv := node3d(fctl, "FishingTraderVisuals", Vector3(15, 0.6, -41.7))
	for i in 3:
		Fishing.rod(fv, Vector3(i * 0.16, 0.04, 0), Vector3(i * 0.09, 1.9 + i * 0.12, 0.4), i)
	Fishing.box(fv, "TackleCase", Vector3(0.9, 0.11, 0), Vector3(0.48, 0.22, 0.30), Color("4c5545"))
	for i in 3:
		var sm := SphereMesh.new(); sm.radius = 0.045; sm.height = 0.13; sm.radial_segments = 10; sm.rings = 5
		mi(fv, "GroundBobber" + str(i), sm, Fishing.material(Color("c75a36")), Vector3(0.8 + i * 0.13, 0.05, 0.25))
	# inn: stand-ins incl. parts that must keep their material / mesh
	var inn := node3d(world, "SettlementInnExpansion")
	var innb := node3d(inn, "Inn", Vector3(0, 0, 50))
	mi(innb, "DeckPlank", boxm(Vector3(2.4, 0.05, 0.22)), smat("#7a5a3c"), Vector3(0, 0.6, 0))
	mi(innb, "RailPost", boxm(Vector3(1, 1, 1)), smat("#6b4e33"), Vector3(1, 1, 0), Vector3(0.09, 1.1, 0.09))
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.1; cyl.bottom_radius = 0.12; cyl.height = 2.5; cyl.radial_segments = 8
	mi(innb, "Column", cyl, smat("#cfc4ad"), Vector3(2, 1.25, 0))
	var glow := smat("#ffd28a"); glow.emission_enabled = true; glow.emission = Color("#ffb050")
	mi(innb, "WallLanternGlass", boxm(Vector3(0.14, 0.2, 0.14)), glow, Vector3(0, 2, 0))
	var tex := smat("#ffffff"); tex.albedo_texture = PlaceholderTexture2D.new()
	mi(innb, "PaintedSign", boxm(Vector3(1.2, 0.4, 0.04)), tex, Vector3(0, 2.6, 0))
	var glass := smat("#a0c8e080"); glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi(innb, "WindowPane", boxm(Vector3(0.8, 1.0, 0.02)), glass, Vector3(3, 1.5, 0))
	mi(innb, "Paper", boxm(Vector3(0.2, 0.3, 0.001)), smat("#efe6cc"), Vector3(3, 1.5, 0.1))
	var hidden := mi(innb, "HiddenBox", boxm(Vector3(1, 1, 1)), smat("#777777"), Vector3(4, 1, 0)); hidden.visible = false
	var lake := node3d(world, "InnLakesideV088")
	var facade := node3d(lake, "LakesideFacade")
	mi(facade, "WindowFrame", boxm(Vector3(1.0, 0.08, 0.1)), smat("#5b4330"), Vector3(0, 1.4, 0))
	# tailor: blockout under P2 (hidden in game) + a Midstyle branch + staff branch: all skipped
	var tailor := node3d(world, "TailorAtelier", Vector3(-30, 0, 0))
	mi(tailor, "TextileRailBar", boxm(Vector3(1.6, 0.04, 0.04)), smat("#3f3a33"), Vector3(0, 1.8, 0))
	var mid := node3d(tailor, "MidstyleDressForm"); mi(mid, "Torso", boxm(Vector3(0.4, 0.6, 0.3)), smat("#ccbbaa"))
	var p2 := node3d(tailor, "P2TailorDyesStall"); mi(p2, "Shell", boxm(Vector3(4, 3, 4)), smat("#ccbbaa"))
	var staff := node3d(tailor, "CoverageStudy_Tailor"); mi(staff, "Prop", boxm(Vector3(0.3, 0.3, 0.3)), smat("#ccbbaa"))
	return world

func snapshot(world: Node3D) -> Dictionary:
	var s := {}
	for m in world.find_children("*", "MeshInstance3D", true, false):
		s[str(world.get_path_to(m))] = {"xf": m.global_transform, "aabb": m.get_aabb(), "mesh": m.mesh, "mat": m.material_override, "vis": m.is_visible_in_tree()}
	return s

func run():
	# kit: bevel box keeps extents, normals point outward, faces wind with their normals
	var bb := Kit.bevel_box(Vector3(2.0, 0.5, 0.3), Vector3(0.03, 0.03, 0.03), 2)
	check(bb.get_aabb().size.distance_to(Vector3(2.0, 0.5, 0.3)) < 0.0005, "bevel box keeps size")
	check(bb.get_aabb().get_center().length() < 0.0005, "bevel box centred")
	var a := bb.surface_get_arrays(0)
	var vtx: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var outward := true
	for i in vtx.size():
		if nrm[i].dot(vtx[i]) <= 0.0: outward = false
	check(outward, "bevel box normals outward")
	var wound := true
	for t in range(0, idx.size(), 3):
		var fn := (vtx[idx[t + 2]] - vtx[idx[t]]).cross(vtx[idx[t + 1]] - vtx[idx[t]])
		if fn.length() > 1e-9 and fn.dot(nrm[idx[t]]) < 0.0: wound = false
	check(wound, "bevel box front faces match normals")
	check(Kit.tris(bb) <= 300 and Kit.tris(bb) >= 100, "bevel box 100-300 tris (%d)" % Kit.tris(bb))
	check(Kit.tris(Kit.bevel_box(Vector3(0.05, 0.05, 0.05), Vector3(0.007, 0.007, 0.007), 1)) <= 120, "small bevel box <=120 tris")
	check(Kit.bevel_box(Vector3(2.0, 0.5, 0.3), Vector3(0.03, 0.03, 0.03), 2) == bb, "bevel box cached")
	var bc := Kit.bevel_cylinder(0.12, 0.1, 2.5, 24)
	check(absf(bc.get_aabb().size.y - 2.5) < 0.0005 and absf(bc.get_aabb().size.x - 0.24) < 0.002, "bevel cylinder keeps extents")
	var m1 := Kit.pbr("wood", Color("#7a5a3c"))
	check(m1.normal_enabled and m1.normal_texture != null and m1.roughness_texture != null and m1.ao_texture != null, "pbr wood has normal + ORM")
	check(m1.uv1_triplanar and m1.uv1_world_triplanar, "pbr triplanar world")
	check(m1.albedo_color == Color("#7a5a3c") and m1.albedo_texture == null, "pbr keeps art colour")
	check(Kit.pbr("wood", Color("#7a5a3c")) == m1, "pbr cached")
	check(Kit.pbr("metal", Color("#888888")).metallic > 0.5, "pbr metal metallic")
	for k in Kit.SETS:
		for p in Kit.SETS[k].slice(0, 2):
			if p != "": check(ResourceLoader.exists(p), "texture on main: " + p)

	var world := build_world()
	await process_frame
	var before := snapshot(world)
	var cols_before := world.find_children("*", "CollisionObject3D", true, false).size()
	var r := Install.apply(world)
	report["apply"] = r
	check(r.ok, "apply ok")
	for id in Install.TARGETS:
		check(r.items[id].roots >= 1, id + " root found")
		check(r.items[id].replaced >= 1, id + " replaced meshes")
	var after := snapshot(world)
	check(after.size() == before.size(), "no meshes added or removed")
	check(world.find_children("*", "CollisionObject3D", true, false).size() == cols_before, "colliders untouched")
	var kept := ["SettlementInnExpansion/Inn/WallLanternGlass", "SettlementInnExpansion/Inn/PaintedSign", "SettlementInnExpansion/Inn/WindowPane"]
	for path in before:
		var b0: Dictionary = before[path]; var b1: Dictionary = after[path]
		check(b0.xf.is_equal_approx(b1.xf), "transform kept " + path)
		var skipped: bool = path.contains("Midstyle") or path.contains("P2Tailor") or path.contains("CoverageStudy") or path.ends_with("Paper") or not b0.vis
		if skipped:
			check(b1.mesh == b0.mesh and b1.mat == b0.mat, "left alone " + path)
			continue
		if not (b0.mesh is PrimitiveMesh): continue
		check(b1.mesh != b0.mesh, "mesh upgraded " + path)
		check(not (b1.mesh is PrimitiveMesh), "no primitive left " + path)
		var hero: bool = path.contains("PantryJar") or path.contains("PantryLid") or path.contains("Bobber") or path.contains("Reel")
		if not hero:
			check(b1.aabb.size.distance_to(b0.aabb.size) < (0.03 * b0.aabb.size.length() if b0.mesh is SphereMesh else 0.002), "extents kept %s %s -> %s (%s)" % [path, b0.aabb.size, b1.aabb.size, b0.mesh.get_class()])
		else:
			check(b0.aabb.grow(0.035).encloses(b1.aabb), "hero shape inside source bounds " + path)
		if path in kept:
			check(b1.mat == b0.mat, "material kept " + path)
		elif b0.mat is StandardMaterial3D:
			check(b1.mat is StandardMaterial3D and b1.mat.normal_enabled and b1.mat.uv1_world_triplanar, "pbr material " + path)
			check(b1.mat.albedo_color.is_equal_approx(b0.mat.albedo_color), "colour kept " + path)
	# cooking hero props + kinds
	var ck: Dictionary = r.items.cooking
	check(ck.hero == 6, "3 crocks + 3 lids modelled (%d)" % ck.hero)
	check(ck.kinds.get("wicker", 0) == 5, "basket parts wicker (%d)" % ck.kinds.get("wicker", 0))
	check(ck.kinds.get("leaf", 0) == 9, "hanging herbs leaf (%d)" % ck.kinds.get("leaf", 0))
	check(ck.kinds.get("ceramic", 0) == 6, "jars + fish ceramic (%d)" % ck.kinds.get("ceramic", 0))
	var fs: Dictionary = r.items.fishing
	check(fs.hero == 6, "3 reels + 3 bobbers modelled (%d)" % fs.hero)
	check(fs.kinds.get("metal", 0) >= 3, "reels metal")
	var mk: Dictionary = r.items.market
	check(mk.kinds.get("cloth", 0) >= 3 and mk.kinds.get("metal", 0) >= 3, "awnings cloth, bronze trim metal")
	# budget: under 330 tris per replaced mesh on average, and bounded totals
	var tb := 0; var ta := 0; var rep := 0
	for id in r.items: tb += r.items[id].tris_before; ta += r.items[id].tris_after; rep += r.items[id].replaced
	report["tris"] = [tb, ta, rep]
	check(rep > 0 and float(ta) / rep < 330.0, "avg tris per replaced mesh < 330 (%.0f)" % (float(ta) / maxi(rep, 1)))
	# idempotent
	var r2 := Install.apply(world)
	var again := 0
	for id in r2.items: again += r2.items[id].replaced
	check(again == 0, "second apply changes nothing")
	world.queue_free(); await process_frame
	# per-item and global switches
	OS.set_environment("ITEM12_FISHING", "off")
	var w2 := build_world(); await process_frame
	var r3 := Install.apply(w2)
	check(r3.items.fishing.get("skipped", false) and r3.items.inn.replaced >= 1, "ITEM12_FISHING=off skips fishing only")
	var bob := w2.get_node("FishingTraderVisualController/FishingTraderVisuals/GroundBobber0") as MeshInstance3D
	check(bob.mesh is SphereMesh, "fishing kept main meshes when off")
	OS.set_environment("ITEM12_FISHING", "")
	OS.set_environment("ITEM12_MEDIUM", "off")
	check(not Install.enabled(), "ITEM12_MEDIUM=off disables")
	OS.set_environment("ITEM12_MEDIUM", "")
	w2.queue_free(); await process_frame
	print(MARKER, JSON.stringify({"checks": checks, "failures": failures, "report": report}))
	quit(0 if failures.is_empty() else 1)
