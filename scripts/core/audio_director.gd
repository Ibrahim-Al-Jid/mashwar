class_name AudioDirector
extends RefCounted
## The mix. Five buses, a compressor and a limiter on Master, and one place that knows how loud each
## part of the game is meant to be.
##
## The loudness target is a peak, not a loudness unit: the limiter's ceiling is -1 dBFS, so nothing
## clips on a phone speaker whatever the sum of the parts does, and the parts sit under it at fixed
## trims. Measuring LUFS would need an analyser over a real programme of sound and there is no
## programme yet: the pack's own files arrive in 6.1 and the trims are what the mix is built on
## until then. This is the one place to change them.
##
## Ducking is a bus operation, not a per-player one: one thing steps back, whoever is playing on it
## stops fighting the thing that must be heard, and the player objects never learn about each other.

const MASTER := "Master"
const MUSIC := "Music"
const UI := "UI"
const ENGINE := "Engine"
const AMBIENCE := "Ambience"

## Music sits lowest because it runs for minutes at a time; the interface is the thing a player must
## never miss; the engine is present but not the subject of the game; the street is a bed.
const PARTS := [MUSIC, UI, ENGINE, AMBIENCE]
const TRIM_DB := {
	MUSIC: -6.0,
	UI: -2.0,
	ENGINE: -3.0,
	AMBIENCE: -9.0,
}

## The ceiling is -1.5 dBFS rather than -1: a limiter that holds the samples under -1 still lets the
## waveform between two samples reach about -0.9, and it is the between-samples peak that a converter
## and a small driver see. Half a decibel of margin is what makes the mix's own -1 dBTP true-peak
## criterion true rather than nearly true, and a phone speaker distorts well before a headphone does.
const CEILING_DB := -1.5
## What a phone's own speaker cannot move: below about this, the driver is spending excursion and
## headroom on sound the player does not hear, and the limiter is ducking the part they can. The
## high-pass is on Master, in front of everything, and it is the reason the mix keeps its ceiling.
const HIGH_PASS_HZ := 150.0
## The makeup the chain adds back after the compressor. The pack is levelled conservatively (loops to
## -26 dBFS A-weighted, one-shots to -6 dBFS peak) and the trims are low on purpose, so without this
## the whole programme sits about 12 dB under the ceiling and a phone at full volume is quiet. The
## number is set so the worst stack the game can reach lands just under the ceiling and the limiter
## catches what is left.
const MAKEUP_DB := 10.0
const COMPRESSOR_THRESHOLD_DB := -18.0
const COMPRESSOR_RATIO := 3.0
const COMPRESSOR_ATTACK_US := 6000.0
const COMPRESSOR_RELEASE_MS := 120.0

static var _ensured := false
static var _base_db := {}
static var _duck_db := {}
static var _duck_generation := {}


## Build the mix, or find it already built. Called by anything that is about to make a sound, so the
## buses exist before the first player is assigned to one and nothing has to remember to set them up.
static func ensure() -> bool:
	for name in PARTS:
		var index := AudioServer.get_bus_index(name)
		if index == -1:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, name)
			AudioServer.set_bus_send(index, MASTER)
			AudioServer.set_bus_volume_db(index, float(TRIM_DB[name]))
			_base_db[name] = float(TRIM_DB[name])
		elif not _base_db.has(name):
			_base_db[name] = AudioServer.get_bus_volume_db(index)
	_ensure_master()
	_ensured = true
	return true


## The bus a part should play on, or Master when the mix has not been built: a sound on the wrong
## bus is a mix problem, a sound on a bus that does not exist is an error.
static func bus(name: String) -> String:
	return name if AudioServer.get_bus_index(name) != -1 else MASTER


static func trim(name: String) -> float:
	if _base_db.has(name):
		return float(_base_db[name])
	var index := AudioServer.get_bus_index(name)
	return AudioServer.get_bus_volume_db(index) if index != -1 else 0.0


## Move a bus's resting level. The radio's own -14 dB lives on its player, not here.
static func set_trim(name: String, db: float) -> void:
	var index := AudioServer.get_bus_index(name)
	if index == -1:
		return
	_base_db[name] = db
	AudioServer.set_bus_volume_db(index, db + float(_duck_db.get(name, 0.0)))


## Step a bus back by db for seconds, then lift it again. Two ducks that overlap keep the deeper of
## the two and the later one owns the release, so a short event inside a long one cannot end it early.
static func duck(name: String, db: float, seconds: float) -> bool:
	var index := AudioServer.get_bus_index(name)
	if index == -1:
		return false
	if not _base_db.has(name):
		_base_db[name] = AudioServer.get_bus_volume_db(index)
	var depth := minf(float(_duck_db.get(name, 0.0)), -absf(db))
	_duck_db[name] = depth
	AudioServer.set_bus_volume_db(index, float(_base_db[name]) + depth)
	var generation := int(_duck_generation.get(name, 0)) + 1
	_duck_generation[name] = generation
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and seconds > 0.0:
		tree.create_timer(seconds).timeout.connect(func() -> void:
			if int(_duck_generation.get(name, 0)) == generation:
				unduck(name))
	return true


static func unduck(name: String) -> void:
	var index := AudioServer.get_bus_index(name)
	_duck_db.erase(name)
	_duck_generation[name] = int(_duck_generation.get(name, 0)) + 1
	if index == -1:
		return
	AudioServer.set_bus_volume_db(index, float(_base_db.get(name, 0.0)))


## How far a bus is stepped back right now, in dB, and 0 when it is at its trim.
static func ducked_db(name: String) -> float:
	return float(_duck_db.get(name, 0.0))


## A file the pack supplies, or null when it has not been dropped in yet. The import pipeline is the
## usual route and the one a built game uses; a file that has not been imported yet is read straight
## off disk, so a pack dropped into a dev build plays without an editor pass over it. One function,
## because three loaders asking the same question three ways is how one of them ends up quietly
## ignoring a file the other two play.
static func pack_stream(path: String) -> AudioStream:
	if path == "":
		return null
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream != null:
		return stream
	if not FileAccess.file_exists(path):
		return null
	if path.ends_with(".ogg"):
		return AudioStreamOggVorbis.load_from_file(path)
	if path.ends_with(".wav"):
		return AudioStreamWAV.load_from_file(path)
	if path.ends_with(".mp3"):
		return AudioStreamMP3.load_from_file(path)
	return null


## What the mix is, for a test or a report to read rather than guess.
static func describe() -> Dictionary:
	var parts := {}
	for name in PARTS:
		var index := AudioServer.get_bus_index(name)
		parts[name] = {
			"exists": index != -1,
			"volume_db": AudioServer.get_bus_volume_db(index) if index != -1 else 0.0,
			"trim_db": trim(name),
			"duck_db": ducked_db(name),
			"send": AudioServer.get_bus_send(index) if index != -1 else "",
		}
	var master := AudioServer.get_bus_index(MASTER)
	var effects: Array = []
	for i in AudioServer.get_bus_effect_count(master):
		effects.append(AudioServer.get_bus_effect(master, i).get_class())
	return {
		"bus_count": AudioServer.bus_count,
		"parts": parts,
		"master_effects": effects,
	}


static func _ensure_master() -> void:
	var master := AudioServer.get_bus_index(MASTER)
	if master == -1:
		return
	var has_compressor := false
	var has_limiter := false
	var has_high_pass := false
	for i in AudioServer.get_bus_effect_count(master):
		var effect := AudioServer.get_bus_effect(master, i)
		if effect is AudioEffectCompressor:
			has_compressor = true
		elif effect is AudioEffectHardLimiter:
			has_limiter = true
		elif effect is AudioEffectHighPassFilter:
			has_high_pass = true
	# The band a phone speaker cannot reproduce comes out first, so the compressor and the limiter
	# are working on what can be heard rather than on a bass line nobody hears.
	if not has_high_pass:
		var high_pass := AudioEffectHighPassFilter.new()
		high_pass.cutoff_hz = HIGH_PASS_HZ
		AudioServer.add_bus_effect(master, high_pass, 0)
	# Compression before the ceiling: the compressor does the gentle work on a phone speaker, the
	# limiter is the guarantee that nothing leaves over -1 dBFS.
	if not has_compressor:
		var compressor := AudioEffectCompressor.new()
		compressor.threshold = COMPRESSOR_THRESHOLD_DB
		compressor.ratio = COMPRESSOR_RATIO
		compressor.attack_us = COMPRESSOR_ATTACK_US
		compressor.release_ms = COMPRESSOR_RELEASE_MS
		compressor.gain = MAKEUP_DB
		AudioServer.add_bus_effect(master, compressor)
	if not has_limiter:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = CEILING_DB
		limiter.pre_gain_db = 0.0
		AudioServer.add_bus_effect(master, limiter)
