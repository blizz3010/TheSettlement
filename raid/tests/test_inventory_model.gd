extends SceneTree
## PR #7 (item 15b follow-up): the in-game inventory equipment preview shows the real
## Appearance-Proof rig (inventory_model_preview.gd) instead of the head-graft mannequin
## (clothing_preview.gd). Drives the real inventory panel with the settlement adapter's
## node_added hook and checks the swap, the saved look, worn clothing, worn tiered gear art,
## re-render stability, that unrelated clothing previews are left alone, and the adapter wiring.
## Headless; disposable profile from the runner (writes nothing).
const InventoryPanel = preload("res://scripts/inventory_panel.gd")
const Inventory = preload("res://scripts/inventory_state.gd")
const ClothingPreview = preload("res://scripts/clothing_preview.gd")
const Hook = preload("res://raid/scripts/inventory_model_hook.gd")
const RigPreview = preload("res://raid/scripts/inventory_model_preview.gd")
var failures: Array = []
var checks := 0
var facts := {}

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize():
	call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func run():
	node_added.connect(Hook.on_node_added)
	var inv = Inventory.new()
	for slot in ["jacket", "pants", "gloves", "boots", "helmet"]:
		var def = "helmet_basic" if slot == "helmet" else "basic_" + slot
		var id = "t_" + slot
		inv.equipment_owned[id] = {"id": id, "definition_id": def, "variant_id": "basic", "dyes": {}, "location": "equipped"}
		inv.equipment_slots[slot] = id
	var look = {"name": "Settler", "cheek": 0.0, "hair": "hair_bob01_v1", "brows": "brow_001_v1", "eyes": "eye_blue_v1", "hair_tint": "natural"}
	var panel = InventoryPanel.new(); root.add_child(panel)
	await frames(3)
	panel.render(inv, false, "", look); panel.show()
	await frames(6)
	var controls = panel.equipment_editor
	var preview = controls.character_preview
	check(is_instance_valid(preview) and preview.get_script() == RigPreview, "preview swapped to the real-rig stage")
	check(preview.model_ok, "real rig loaded")
	facts["preview"] = preview.get_script().resource_path
	check(preview.get_parent() == controls.equipment_row, "preview sits in the equipment row")
	var old_count := 0
	for n in controls.equipment_row.get_children(): if n.get_script() == ClothingPreview: old_count += 1
	check(old_count == 0, "head-graft preview removed from the row")
	check(controls.equipment_row.get_child_count() == 3, "row keeps left slots / preview / right slots")
	check(controls.equipment_row.get_child(1) == preview, "preview keeps the middle position")
	# Saved look.
	check(preview.selected_appearance.get("hair", "") == "hair_bob01_v1", "saved hair applied")
	check(preview.rig_meshes["hair_bob01_v1"].visible and not preview.rig_meshes["hair_short02_v1"].visible, "only the saved hair style shows")
	check(preview.rig_meshes["eye_blue_v1"].visible and not preview.rig_meshes["eye_brown_v1"].visible, "saved eyes show")
	check(preview.rig_meshes["brow_001_v1"].visible and not preview.rig_meshes["brow_009_v1"].visible, "saved brows show")
	# Worn clothing.
	for slot in ["jacket", "pants", "gloves", "boots", "helmet"]:
		check(preview.garments.has(slot) and (preview.garments[slot] as Node3D).visible, "worn %s shows on the rig" % slot)
	facts["default_outfit_with_all_worn"] = preview.default_outfit_pieces()
	# Re-render (inventory refresh) keeps the swapped preview and follows changes.
	inv.equipment_slots["jacket"] = ""
	inv.equipment_owned.erase("t_jacket")
	panel.render(inv, false, "", look)
	await frames(4)
	check(controls.character_preview == preview, "re-render keeps the same real-rig preview")
	check(controls.equipment_row.get_child_count() == 3, "re-render does not add a second preview")
	check(not (preview.garments["jacket"] as Node3D).visible, "unequipped jacket hides on re-render")
	check(preview.default_outfit_pieces().has("shirt"), "default shirt steps back in without a jacket")
	# Worn tiered gear art (E1) on the inventory rig.
	var shown: Array = preview.show_gear(["gear_body_armor_t2", "gear_helmet_t2", "gear_visor_t2"])
	facts["gear_shown"] = shown
	check(shown.has("gear_body_armor_t2") and shown.has("gear_helmet_t2"), "worn T2 vest and helmet show on the inventory rig")
	check(shown.has("gear_visor_t2"), "same-tier visor shows with its helmet")
	# Unrelated clothing previews (e.g. the tailor's dye preview) are never swapped.
	var box = HBoxContainer.new(); root.add_child(box)
	var other = ClothingPreview.new(); box.add_child(other)
	await frames(3)
	check(is_instance_valid(other) and other.get_parent() == box, "clothing preview outside the equipment controls is untouched")
	# Adapter wiring: the settlement adapter connects and disconnects the hook.
	var src := FileAccess.get_file_as_string("res://raid/scripts/ship_settlement_preview.gd")
	check(src.contains("node_added.connect(InventoryModelHook.on_node_added)"), "adapter connects the hook in _enter_tree")
	check(src.contains("node_added.disconnect(InventoryModelHook.on_node_added)"), "adapter disconnects the hook in _exit_tree")
	node_added.disconnect(Hook.on_node_added)
	panel.queue_free(); box.queue_free()
	await frames(3)
	print("INVENTORY_MODEL_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)
