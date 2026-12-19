extends SceneTree
## What the mix costs, measured against a known workload.
##
## The gate asks for the audio bus under 2 ms in the profiler. That number is the phone's to give:
## this script builds the game's five buses exactly as the game builds them, puts a stated number of
## looping voices on them and plays the worst stack, so whatever the profiler reads is read against a
## workload somebody can repeat.
##
##   MASHWAR_MIX_VOICES=12 godot --path . --script res://scripts/dev/mix_probe.gd
##
## With a window on screen it renders the whole time, which is what the frame budget has to survive.
## MASHWAR_MIX_BARE=1 builds a bare Master with no buses and no effects, so the difference between the
## two runs is the cost of the mix itself.

const SECONDS := 6.0

var _voices: Array[AudioStreamPlayer] = []


func _initialize() -> void:
	# The pid, so a profiler or a sampling tool outside the engine can find this process's threads:
	# the engine exposes no mix-time monitor, and the audio thread's own CPU time is the closest
	# measurement there is to what the profiler shows.
	var pid_file := FileAccess.open("user://mix_pid.txt", FileAccess.WRITE)
	if pid_file != null:
		pid_file.store_string(str(OS.get_process_id()))
		pid_file.close()
	await process_frame
	var voices := int(OS.get_environment("MASHWAR_MIX_VOICES")) if OS.get_environment("MASHWAR_MIX_VOICES") != "" else 12
	var bare := OS.get_environment("MASHWAR_MIX_BARE") == "1"
	var buses: Array = ["Master"]
	if not bare:
		AudioDirector.ensure()
		buses = [AudioDirector.MUSIC, AudioDirector.UI, AudioDirector.ENGINE, AudioDirector.AMBIENCE]
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 4.0
	AudioServer.add_bus_effect(0, capture)
	var per_bus := int(ceil(float(voices) / float(buses.size())))
	var made := 0
	for bus in buses:
		for i in per_bus:
			if made >= voices:
				break
			_play(AudioDirector.bus(bus) if not bare else "Master", 220.0 + 40.0 * float(made))
			made += 1
	print("[mix] pid=%d mode=%s voices=%d buses=%d driver=%s rate=%d" % [OS.get_process_id(),
		"bare" if bare else "game", made, AudioServer.bus_count, AudioServer.get_driver_name(), AudioServer.get_mix_rate()])
	print("[mix] layout: %s" % str(_layout()))
	await create_timer(0.5).timeout
	capture.clear_buffer()
	var started := Time.get_ticks_usec()
	await create_timer(SECONDS).timeout
	var frames := capture.get_frames_available()
	var elapsed := float(Time.get_ticks_usec() - started) / 1000000.0
	var peak := 0.0
	for v in capture.get_buffer(frames):
		peak = maxf(peak, absf(v.x))
	print("[mix] mixed %d frames in %.2f s (%.0f frames/s), %d buffers of 1024, peak %.3f (%.2f dBFS)" % [
		frames, elapsed, float(frames) / maxf(elapsed, 0.001), int(float(frames) / 1024.0), peak, linear_to_db(maxf(peak, 0.0001))])
	quit(0)


func _play(bus: String, hz: float) -> void:
	var frames := 22050
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(sin(TAU * hz * float(i) / 22050.0) * 0.4 * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	root.add_child(player)
	player.play()
	_voices.append(player)


func _layout() -> Array:
	var out := []
	for i in AudioServer.bus_count:
		var effects := []
		for e in AudioServer.get_bus_effect_count(i):
			effects.append(AudioServer.get_bus_effect(i, e).get_class())
		out.append("%s %.1f dB -> %s %s" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i),
			AudioServer.get_bus_send(i), str(effects)])
	return out
