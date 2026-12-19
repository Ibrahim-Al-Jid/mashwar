class_name Onboarding
extends Node
## The first shift, said one step at a time. A stranger installs the game, and nothing in it tells
## him that a job is taken with the same key that loads it, or that the arrow on the road is a drop
## rather than a shop.
##
## It watches the job system rather than driving it: every step is a state the job is already in,
## so the guide cannot get out of step with the game and cannot tell a player to do something the
## job will refuse. It runs on the first shift only, and it can be turned off from the first frame.

signal step_changed(step: String)
signal finished

## The steps in order, and the line each one says. "done" is the one that ends the guide.
const STEPS := ["take", "to_pickup", "load", "to_drop", "hand_over", "done"]


var jobs: JobSystem = null
var hud: Hud = null
var vehicle: Node3D = null

var active := false
var _step := ""
var _seen: Array[String] = []
## How long the closing line stays up once the delivery is done.
const DONE_SECONDS := 4.5
var _done_left := 0.0


## Attach the guide to a running game. `first_shift` is the caller's answer to "has this player
## ever finished a delivery", which is the only thing that decides whether the guide runs at all.
static func attach(parent: Node, the_jobs: JobSystem, the_hud: Hud, the_vehicle: Node3D,
		first_shift: bool) -> Onboarding:
	var node := Onboarding.new()
	node.name = "Onboarding"
	node.jobs = the_jobs
	node.hud = the_hud
	node.vehicle = the_vehicle
	node.active = first_shift
	parent.add_child(node)
	return node


func _ready() -> void:
	if jobs == null:
		active = false
		return
	jobs.accepted.connect(_on_accepted)
	jobs.loaded.connect(_on_loaded)
	jobs.delivered.connect(_on_delivered)
	if active:
		_set_step("take")


## Turning the guide off keeps it off: a player who knows how to drive does not want to be told
## again on the next shift.
func skip() -> void:
	active = false
	if hud != null:
		hud.clear_guide()


func step() -> String:
	return _step


func prompt() -> String:
	if _step == "":
		return ""
	return Locale.shared().t("guide." + _step)


## Every step the guide actually showed, in order. What a test reads to say the whole first shift
## was walked rather than jumped.
func seen_steps() -> Array:
	return _seen.duplicate()


func _process(delta: float) -> void:
	if _done_left > 0.0:
		_done_left -= delta
		if _done_left <= 0.0 and hud != null:
			hud.clear_guide()
		return
	if not active or jobs == null or vehicle == null:
		return
	# The two steps that are a place rather than a state: being at the shop, and being at the drop.
	if _step == "to_pickup" and jobs.in_pickup_range(_flat()):
		_set_step("load")
	elif _step == "to_drop" and jobs.in_drop_range(_flat()):
		_set_step("hand_over")
	# How far the thing the step names is, so the card says what "the pickup is marked" means on a
	# road with three turnings between here and it.
	if hud == null:
		return
	if _step == "take" or _step == "to_pickup":
		hud.set_guide_distance(_flat().distance_to(jobs.pickup_position()))
	elif _step == "to_drop":
		hud.set_guide_distance(_flat().distance_to(jobs.drop_position()))
	else:
		hud.set_guide_distance(-1.0)


func _flat() -> Vector2:
	return Vector2(vehicle.global_position.x, vehicle.global_position.z)


func _on_accepted(_job: Job) -> void:
	if not active:
		return
	_set_step("to_pickup")


func _on_loaded(_job: Job) -> void:
	if not active:
		return
	_set_step("to_drop")


func _on_delivered(_job: Job, _quote: Dictionary) -> void:
	if not active:
		return
	_set_step("done")
	# The last line stays on the screen for a moment after the hand-over: it is the sentence that
	# explains what just happened, and a card that vanishes with the press teaches nothing.
	_done_left = DONE_SECONDS
	finished.emit()
	active = false


func _set_step(step: String) -> void:
	if _step == step:
		return
	_step = step
	_seen.append(step)
	if hud != null:
		var index := STEPS.find(step) + 1
		hud.set_guide("guide." + step, index, STEPS.size())
	step_changed.emit(step)
