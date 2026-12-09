extends SceneTree
## How many stray joins a world needs, and which two pieces each one joined, across seeds. A
## count that moves with the seed means the district graphs are leaving pieces behind and this
## pass is hiding them rather than the join rule being unable to know better.
##   godot --headless --path . --script res://scripts/dev/stray_count.gd -- <seed> [seed...]

func _initialize() -> void:
	WorldLayout.reload()
	var seeds: Array = OS.get_cmdline_user_args()
	for entry in seeds:
		var seed_value := int(entry)
		var builder := WorldBuilder.new()
		builder.build(seed_value)
		var strays: Array = []
		for connector in builder.connectors:
			if String(connector["a"]) == "stray":
				strays.append("%s->%s" % [connector.get("from", "?"), connector.get("to", "?")])
		print("SEED %d strays %d %s" % [seed_value, strays.size(), str(strays)])
	quit(0)
