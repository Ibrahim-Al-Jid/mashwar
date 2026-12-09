extends SceneTree
## Runs the real game for a few seconds and reports what the audio parts are doing inside it, so a
## green test is not the only evidence that the game makes a sound.
##
##   MASHWAR_AUTOPLAY=1 xvfb-run -a godot --path . --rendering-driver opengl3 \
##     --script res://scripts/dev/audio_wiring_probe.gd
##
## The scene is the game's own main scene, not a stand-in: whatever this prints is what the build
## the player runs does. It drives the vehicle for the first stretch, then holds the horn for a few
## frames and releases it, and prints the read-backs the audio lane exposes.

const WARMUP := 90
const DRIVE := 60
const HOLD := 12


func _initialize() -> void:
	await process_frame
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in WARMUP:
		await physics_frame
	var vehicle: Vehicle = scene.get("vehicle")
	var audio: Node = scene.get_node_or_null("VehicleAudio")
	var ambience: Node = scene.get_node_or_null("Ambience")
	var train: Node = scene.get_node_or_null("TrainAudio")
	var ui: Node = scene.get_node_or_null("UiAudio")
	var radio: Node = scene.get_node_or_null("Radio")
	print("[probe] parts: vehicle_audio=%s ambience=%s train=%s ui=%s radio=%s" % [
		audio != null, ambience != null, train != null, ui != null, radio != null])
	if audio == null or vehicle == null:
		quit(1)
		return
	print("[probe] vehicle %s at %.2f km/h, engine sounding %s, pitch %.2f" % [
		String(vehicle.spec.get("id", "?")), vehicle.speed_kmh(),
		audio.is_engine_sounding(), audio.engine_pitch()])
	# Drive: the autoplay rig steers the game's own input, so the speed comes from the game.
	Input.action_press("drive_accelerate")
	for i in DRIVE:
		await physics_frame
	Input.action_release("drive_accelerate")
	print("[probe] after %d frames driving: %.2f km/h, engine sounding %s, pitch %.2f" % [
		DRIVE, vehicle.speed_kmh(), audio.is_engine_sounding(), audio.engine_pitch()])
	var before: int = int(audio.horn_starts)
	scene.set("_horn_held", true)
	for i in HOLD:
		await physics_frame
	var during: bool = audio.is_horn_sounding()
	var started: int = int(audio.horn_starts) - before
	scene.set("_horn_held", false)
	for i in HOLD:
		await physics_frame
	print("[probe] horn: %d start(s) while held for %d frames, sounding during %s, sounding after release %s" % [
		started, HOLD, during, audio.is_horn_sounding()])
	if ambience != null:
		print("[probe] ambience district %s bed %.1f dB crowd %.1f dB playing %s" % [
			ambience.current_district(), ambience.bed_db(), ambience.crowd_db(), ambience.is_bed_playing()])
	if radio != null:
		print("[probe] radio %s" % radio.label_text())
	quit(0)
