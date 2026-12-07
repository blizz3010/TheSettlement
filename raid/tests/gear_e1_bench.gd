extends SceneTree
## Gear art E1 bench (manual, not in the suite): frame time and draw calls per worn kit, relative only
## (llvmpipe here). A row of rigs in the default outfit wears the same kit; kits are measured in
## alternating rounds so drift hits them all alike. Needs a display (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/gear_e1_bench.gd
## Env GEAR_KITS="none;t1;t2;t4;t4v" (tN = helmet + vest of tier N, tNv = plus the same-tier visor, tNve = plus E2,
## tNvec = plus E2 + E3 = full 11-piece kit),
## Add "@raw" / "@policy" / "@fast" for the R0 gear draw modes (GEAR_KITS="t1vec@raw;t1vec@fast").
## GEAR_RIGS=6, GEAR_FRAMES=40, GEAR_ROUNDS=3. Prints GEAR_E1_BENCH {kit: {ms, draw_calls, primitives}}.
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")

func _initialize():
	call_deferred("run")

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

## A kit may carry a draw mode after "@": raw (per piece, every piece casts = before R0), policy (per piece + shadow
## budget: the small slots and the covered default outfit cast nothing), fast (policy + one LOD1 shadow proxy for the
## rest, as the raid avatar wears it), piecesoff (diagnostic: no shadow from the kit at all). No suffix = policy.
func kit_ids(kit_spec: String) -> Array:
	var kit := kit_spec.get_slice("@", 0)
	if kit == "none": return []
	var t := int(kit.substr(1, 1))
	var suf := kit.substr(2)
	var ids := ["gear_helmet_t%d" % t, "gear_body_armor_t%d" % t]
	if suf.contains("v"): ids.append("gear_visor_t%d" % t)
	# E2: "tNve" = helmet + visor + vest + headset, face cover, rig, backpack of tier N.
	if suf.contains("e"):
		for slot in ["headset", "face_cover", "tactical_rig", "backpack"]: ids.append("gear_%s_t%d" % [slot, t])
	# E3: "tNvec" = the full 11-piece kit (adds jacket, pants, gloves, boots of tier N).
	if suf.contains("c"):
		for slot in ["jacket", "pants", "gloves", "boots"]: ids.append("gear_%s_t%d" % [slot, t])
	return ids

func run():
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var w := Node3D.new(); root.add_child(w)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("2b3532")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("b9c4c0"); env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.4; sun.shadow_enabled = true; w.add_child(sun)
	var floor := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); floor.mesh = pm; w.add_child(floor)
	var n := env_i("GEAR_RIGS", 6)
	var sks := []
	for i in n:
		var rig: Node3D = (load("res://models/Appearance-Proof.glb") as PackedScene).instantiate()
		w.add_child(rig); rig.position.x = (i - (n - 1) * 0.5) * 0.75
		var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, rig.find_child("ProofBody", true, false) as MeshInstance3D)
		sks.append(sk)
	var cam := Camera3D.new(); cam.fov = 40; w.add_child(cam); cam.current = true
	cam.position = Vector3(0, 1.3, 3.2 + n * 0.45); cam.look_at(Vector3(0, 1.0, 0))
	var kits: Array = Array(OS.get_environment("GEAR_KITS").split(";")) if OS.get_environment("GEAR_KITS") != "" else ["none", "t1", "t2", "t3", "t4", "t4v"]
	var frames := env_i("GEAR_FRAMES", 40)
	var res := {}
	for k in kits: res[k] = {"ms": [], "draw_calls": 0, "primitives": 0, "shown": []}
	for r in env_i("GEAR_ROUNDS", 3):
		for k in kits:
			var shown := []
			var mode: String = k.get_slice("@", 1) if k.contains("@") else "policy"
			for sk in sks:
				if mode == "fast": shown = GearArt.show_worn_fast(sk, kit_ids(k), 0)
				elif mode == "piecesoff":		# diagnostic: per-piece, nothing of the kit casts (no proxy)
					shown = GearArt.show_worn(sk, kit_ids(k), 0, true)
					for c in sk.get_children():
						if c.has_meta("gear_art_id"): (c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				else: shown = GearArt.show_worn(sk, kit_ids(k), 0, mode != "raw")
			for i in 5: await process_frame
			var t := Time.get_ticks_usec()
			for i in frames: await process_frame
			res[k].ms.append((Time.get_ticks_usec() - t) / 1000.0 / frames)
			res[k].draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			res[k].primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			res[k].shown = shown
	for k in kits:
		var ms: Array = res[k].ms; ms.sort()
		res[k]["ms_median"] = snappedf(ms[ms.size() / 2], 0.01)
		res[k].ms = ms.map(func(x): return snappedf(x, 0.01))
	print("GEAR_E1_BENCH ", JSON.stringify({"rigs": n, "frames": frames, "kits": res}))
	quit(0)
