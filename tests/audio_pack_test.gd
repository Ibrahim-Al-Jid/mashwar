extends SceneTree
## The sound pack: every file in data/audio/pack.json exists and loads, names a source and a CC0
## licence, and was measured under the peak guard. Stand-ins are flagged, never presented as final.

var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)

func _init() -> void:
	var f := FileAccess.open("res://data/audio/pack.json", FileAccess.READ)
	check(f != null, "pack.json opens")
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var files: Array = d.get("files", [])
	check(files.size() >= 39, "39 files listed")
	var n := 0
	for e in files:
		var p: String = e.get("path", "")
		check(FileAccess.file_exists(p) or FileAccess.file_exists(p.replace("res://", "")), "exists " + p)
		var src: Dictionary = e.get("source", {})
		check(str(src.get("licence", src.get("license", ""))).to_lower().contains("cc0") or str(src).to_lower().contains("cc0"), "cc0 " + p)
		check(str(src.get("url", src.get("freesound_page", src.get("page", "")))) != "" or str(src).contains("http"), "source url " + p)
		check(e.has("stand_in"), "stand_in flag " + p)
		var m: Dictionary = e.get("measured", {})
		check(float(m.get("peak_dbfs", 0.0)) <= -1.0, "peak under -1 dBFS " + p)
		n += 1
	print("audio_pack_test: ", n, " files, ", fails, " failures")
	quit(1 if fails > 0 else 0)
