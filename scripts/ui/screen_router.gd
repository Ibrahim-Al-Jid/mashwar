class_name ScreenRouter
extends Node
## Every screen the player can open from inside the game goes on one stack and comes off it the
## same way. A screen closes with its own back button, with Escape, with the gamepad's B, or with
## the phone's back gesture, and all four land in the same place: the screen underneath.
##
## The stack exists because "reachable" and "back-navigable" are the same property seen twice. A
## screen nobody can open is dead code; a screen that cannot be left is a trap, and both were
## true of the map before phase 8.

signal stack_changed(depth: int)
## The last screen came off the stack. The caller resumes whatever it paused when it pushed the
## first one.
signal emptied

## Escape, B and the phone's back all arrive as ui_cancel. A screen that wants to keep that key
## for itself (a text field, a slider being dragged) can turn this off while it is on top.
var handles_cancel := true

var _stack: Array[Node] = []
var _closing := false


func push(screen: Node) -> void:
	if screen == null:
		return
	_stack.append(screen)
	if screen.has_signal("closed"):
		screen.connect("closed", _on_screen_closed.bind(screen), CONNECT_ONE_SHOT)
	stack_changed.emit(_stack.size())


## Close the top screen. Returns false when there was nothing to close, so a caller can tell the
## difference between "went back one screen" and "this was already the game".
func back() -> bool:
	if _stack.is_empty():
		return false
	var top: Node = _stack.pop_back()
	_close_node(top)
	stack_changed.emit(_stack.size())
	if _stack.is_empty():
		emptied.emit()
	return true


func depth() -> int:
	return _stack.size()


func top() -> Node:
	return _stack.back() if not _stack.is_empty() else null


func has(screen: Node) -> bool:
	return _stack.has(screen)


## Empty the stack from the top down, for a quit or a return to the main menu. One screen at a
## time, so each one still runs its own close() and none of them is freed out from under a signal.
func clear() -> void:
	while not _stack.is_empty():
		back()


func _close_node(screen: Node) -> void:
	if not is_instance_valid(screen):
		return
	_closing = true
	if screen.has_method("close"):
		screen.call("close")
	_closing = false
	# close() usually hides the screen and frees it on the next frame. Freeing here as well is
	# safe and keeps a screen whose close() only hides from sitting on the stack forever.
	if is_instance_valid(screen) and not screen.is_queued_for_deletion():
		screen.queue_free()


func _on_screen_closed(screen: Node) -> void:
	# A screen closed itself (its own Back button, or a choice that ends it). Take it off the
	# stack without calling close() again.
	if _closing:
		return
	_stack.erase(screen)
	if is_instance_valid(screen) and not screen.is_queued_for_deletion():
		screen.queue_free()
	stack_changed.emit(_stack.size())
	if _stack.is_empty():
		emptied.emit()


func _input(event: InputEvent) -> void:
	if not handles_cancel or _stack.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()
