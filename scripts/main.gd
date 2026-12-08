extends Node3D
## Application root. Phase 1.1 only proves the pipeline: the app boots, draws, and logs.
## Later sub-phases hang the world, the vehicle and the HUD off this node.

const VERSION := "0.1.0"

var _boot_layer: CanvasLayer


func _ready() -> void:
	print("[mashwar] boot %s, Godot %s, %s" % [
		VERSION,
		Engine.get_version_info().string,
		OS.get_name(),
	])
	_build_boot_screen()


func _build_boot_screen() -> void:
	_boot_layer = CanvasLayer.new()
	_boot_layer.name = "BootScreen"
	add_child(_boot_layer)

	var panel := ColorRect.new()
	panel.color = Color(0.11, 0.10, 0.09, 1.0)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boot_layer.add_child(panel)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	_boot_layer.add_child(box)

	var title := Label.new()
	title.text = "Mashwar"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	box.add_child(title)

	var sub := Label.new()
	sub.text = "version %s  -  build pipeline check" % VERSION
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.72, 0.68, 0.62))
	box.add_child(sub)
