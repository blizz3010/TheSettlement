extends Node3D
## Street lamp light budget (road plan §6 "Lamp lights under the Compatibility limits", RQ11; phase R0 (d)).
## Compatibility draws at most 8 omni lights per mesh (rendering/limits/opengl/max_lights_per_object) and has no
## Decals on 4.6.3, and every lit object pays per light. So lamps are data, not lights:
## - register() each lamp position (the kit's mk_light_* markers);
## - a pool of POOL[tier] unshadowed OmniLight3Ds (4 / 8 / 12) moves to the nearest lamps each update;
## - the next GLOW[tier] lamps (24 / 48 / 80) get an additive, unshaded glow quad on the ground instead, all in one
##   MultiMesh (one draw), the decal stand-in from RQ11; lamps farther than that show only their own lens emissive;
## - energies follow `daylight` read-only: off above 0.45, full below 0.22 (the §6 ramp), with a per-lamp stagger
##   0-20 s keyed on its 128 m block so a street doesn't pop on at once; updates skip when daylight moved < 0.001
##   and the camera moved < 1 m.
const POOL := {"low": 4, "medium": 8, "high": 12}
const GLOW := {"low": 24, "medium": 48, "high": 80}
const RANGE := 14.0
const ENERGY := 2.6
const COLOR := Color("ffd9a8")
const GLOW_SIZE := 9.0
const BLOCK := 128.0
const STAGGER_S := 20.0
const DAY_OFF := 0.45
const NIGHT_FULL := 0.22
const HEAD_HEIGHT := 4.6  # B2 truss lamps sit 4.35-4.85 m over the deck
const MAX_LIGHTS_PER_MESH := 8

var tier := "medium"
var lamps := PackedVector3Array()
var stagger := PackedFloat32Array()
var lights: Array[OmniLight3D] = []
var glow: MultiMeshInstance3D
var _last_daylight := -1.0
var _last_cam := Vector3(INF, INF, INF)
var _switch_time := 0.0   # seconds since daylight crossed DAY_OFF downwards (drives the stagger)
var assigned := PackedInt32Array()   # lamp index per pool light (-1 = parked)
var glowing := PackedInt32Array()
var chunk_boxes: Array = []  # world AABBs; pool lights skipped if they would push one over 8

func _init(p_tier := "medium") -> void:
	tier = p_tier
	name = "RoadLampPool"

func _ready() -> void:
	for i in POOL[tier]:
		var l := OmniLight3D.new()
		l.omni_range = RANGE; l.light_color = COLOR; l.shadow_enabled = false; l.light_energy = 0.0; l.visible = false
		l.name = "pool_light_%d" % i
		add_child(l); lights.append(l)
	glow = MultiMeshInstance3D.new(); glow.name = "lamp_glow_quads"
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
	var q := PlaneMesh.new(); q.size = Vector2(GLOW_SIZE, GLOW_SIZE); q.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _glow_texture()
	mat.no_depth_test = false; mat.render_priority = 1
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = mat
	mm.mesh = q; mm.instance_count = GLOW[tier]; mm.visible_instance_count = 0
	glow.multimesh = mm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)

static func _glow_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55)); g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new(); t.gradient = g; t.width = 64; t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5)
	return t

## Lamp head position in world space; the glow quad sits on the ground below it (world y `ground`, default
## head.y - HEAD_HEIGHT).
var grounds := PackedFloat32Array()
func register(head: Vector3, ground := NAN) -> void:
	lamps.append(head)
	grounds.append(head.y - HEAD_HEIGHT if is_nan(ground) else ground)
	var blk := Vector2i(floori(head.x / BLOCK), floori(head.z / BLOCK))
	var h := absi(hash(blk)) % 1000
	stagger.append(float(h) / 1000.0 * STAGGER_S)

func register_chunks(boxes: Array) -> void:
	chunk_boxes = boxes.duplicate()

func register_markers(root: Node, ground := NAN) -> int:
	var n := 0
	for mk in root.find_children("mk_light_*", "Node3D", true, false):
		register((mk as Node3D).global_position, ground); n += 1
	return n

## 0..1 light level from daylight, delayed per lamp by its block stagger once dusk starts.
func level(daylight: float, lamp: int) -> float:
	var base := clampf((DAY_OFF - daylight) / (DAY_OFF - NIGHT_FULL), 0.0, 1.0)
	if base <= 0.0: return 0.0
	var on := clampf((_switch_time - stagger[lamp]) / 2.0, 0.0, 1.0)
	return base * on

## Call once per frame (or less). Returns true when lights moved or changed.
func update(cam_pos: Vector3, daylight: float, dt := 0.0) -> bool:
	if daylight < DAY_OFF: _switch_time += dt
	else: _switch_time = 0.0
	var stagger_running := daylight < DAY_OFF and _switch_time < STAGGER_S + 2.0
	if absf(daylight - _last_daylight) < 0.001 and cam_pos.distance_to(_last_cam) < 1.0 and not stagger_running: return false
	_last_daylight = daylight; _last_cam = cam_pos
	var order := range(lamps.size())
	order.sort_custom(func(a, b): return lamps[a].distance_squared_to(cam_pos) < lamps[b].distance_squared_to(cam_pos))
	assigned.resize(lights.size()); glowing.resize(0)
	for i in lights.size():
		lights[i].visible = false; lights[i].light_energy = 0.0; assigned[i] = -1
	if daylight < DAY_OFF:
		var used := 0
		for li in order:
			if used >= lights.size(): break
			var lv := level(daylight, li)
			if lv <= 0.0: continue
			# tentatively place, then back out if any registered chunk would go over the 8-light cap
			var l := lights[used]
			l.position = to_local(lamps[li]); l.light_energy = ENERGY * lv; l.visible = true
			var over := false
			for box in chunk_boxes:
				if lights_touching(box) > MAX_LIGHTS_PER_MESH: over = true; break
			if over:
				l.visible = false; l.light_energy = 0.0
				continue
			assigned[used] = li; used += 1
	var mm := glow.multimesh
	var gcount := 0
	if daylight < DAY_OFF:
		for li in order:
			if gcount >= GLOW[tier]: break
			if assigned.has(li): continue
			var lv := level(daylight, li)
			if lv <= 0.0: continue
			var p := to_local(lamps[li]); p.y = to_local(Vector3(0, grounds[li], 0)).y + 0.03
			mm.set_instance_transform(gcount, Transform3D(Basis.IDENTITY, p))
			mm.set_instance_color(gcount, Color(COLOR.r * lv, COLOR.g * lv, COLOR.b * lv, 1.0))
			glowing.append(li); gcount += 1
	mm.visible_instance_count = gcount
	return true

## How many pool lights reach into `box` (world AABB): the per-mesh count that must stay within 8.
func lights_touching(box: AABB) -> int:
	var n := 0
	for l in lights:
		if not l.visible: continue
		var c := l.global_position
		var q := Vector3(clampf(c.x, box.position.x, box.end.x), clampf(c.y, box.position.y, box.end.y), clampf(c.z, box.position.z, box.end.z))
		if q.distance_to(c) < l.omni_range: n += 1
	return n
