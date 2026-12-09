extends SceneTree
## What the hero models promise about their wheels, measured instead of assumed: every wheel node
## sits on its own hub, every tyre reaches the road, and the body settles through the suspension
## travel without dragging a wheel off the ground.
##
##   godot --headless --path . --script res://tests/wheel_contact_test.gd
##
## This measures the rig the models are built to, with the compression and extension offsets applied
## here. It is deliberately not a test of the game's suspension: the vehicle code has none yet, and a
## test that implied otherwise would be worse than no test. When that code exists it gets its own.

const MODELS := {
	"motorcycle": "res://assets/models/vehicles/hero/motorcycle.glb",
	"microbus": "res://assets/models/vehicles/hero/microbus.glb",
	"tuk_tuk": "res://assets/models/vehicles/hero/tuk_tuk.glb",
}
## The travel the body settles through, each way. The models are built to a rig, not to a spring
## rate, so this is the depth a body has to survive rather than a number read from a spec.
const TRAVEL := 0.08
const TOLERANCE := 0.01

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % what)


## The lowest point of every mesh under a node, in the space the node's parent is in. The tyre is a
## rotated cylinder, so its AABB has to be transformed rather than its radius trusted.
func _lowest(node: Node, parent_xf: Transform3D) -> float:
	var here := parent_xf
	if node is Node3D:
		here = parent_xf * (node as Node3D).transform
	var lowest := INF
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var box: AABB = here * (node as MeshInstance3D).get_aabb()
		lowest = box.position.y
	for child in node.get_children():
		lowest = minf(lowest, _lowest(child, here))
	return lowest


func _initialize() -> void:
	print("== wheel contact test")
	for name in MODELS:
		var path: String = MODELS[name]
		if not ResourceLoader.exists(path):
			check(false, "%s exists at %s" % [name, path])
			continue
		var scene: Node3D = (load(path) as PackedScene).instantiate()

		var wheels: Array = []
		var body: Node3D = null
		for child in scene.get_children():
			if not (child is Node3D):
				continue
			var node := child as Node3D
			if String(node.name).begins_with("Wheel"):
				wheels.append(node)
			elif String(node.name) == "Body":
				body = node
		check(wheels.size() >= 2, "%s carries its wheels as separate nodes (%d)" % [name, wheels.size()])
		check(body != null, "%s has a Body node to settle" % name)
		if wheels.is_empty() or body == null:
			scene.free()
			continue

		# At rest: every tyre on the road, and the body clear of it.
		var contacts: Array = []
		for wheel: Node3D in wheels:
			contacts.append(_lowest(wheel, Transform3D.IDENTITY))
		for i in contacts.size():
			check(absf(contacts[i]) <= TOLERANCE,
				"%s wheel %d sits on the road (%.4f m off)" % [name, i, contacts[i]])
		var spread := float(contacts.max()) - float(contacts.min())
		check(spread <= TOLERANCE, "%s wheels are all at one height (%.4f m apart)" % [name, spread])
		var rest_body := _lowest(body, Transform3D.IDENTITY)
		check(rest_body >= -TOLERANCE, "%s body is clear of the road at rest (%.4f m)" % [name, rest_body])

		# Full compression and full extension: the body moves through the travel, the wheels stay
		# where the road is. This is the half the done-when asks for, on the model side.
		for state in [["compression", -TRAVEL], ["extension", TRAVEL]]:
			body.position.y = float(state[1])
			var settled := _lowest(body, Transform3D.IDENTITY)
			check(absf((settled - rest_body) - float(state[1])) <= TOLERANCE,
				"%s body moves %.2f m at full %s (%.4f m)" % [name, float(state[1]), String(state[0]), settled - rest_body])
			check(settled >= -TOLERANCE,
				"%s body stays above the road at full %s (%.4f m)" % [name, String(state[0]), settled])
			for i in wheels.size():
				var contact := _lowest(wheels[i], Transform3D.IDENTITY)
				check(absf(contact) <= TOLERANCE,
					"%s wheel %d stays on the road at full %s (%.4f m off)" % [name, i, String(state[0]), contact])
		body.position.y = 0.0
		scene.free()

	print("wheel_contact_test: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
