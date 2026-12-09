class_name PieceCache
## Every building's pieces, kept between builds.
##
## A chunk is rebuilt from scratch whenever it streams back in, which means laying out the bays,
## choosing the archetype's features, looking the shop's name up and making every piece again.
## Those decisions depend only on the building's own inputs, so the pieces are kept and replayed.
##
## The key is those inputs and never a block id or a lot index: a district that is regenerated, a
## height that changes or a shop that is renumbered produces a different key, misses, and builds
## itself again. A cache keyed on identity would go stale silently instead.
static var _pieces := {}
static var hits := 0
static var misses := 0


static func lot_key(lot: Rect2, kind: String, height: float, colour: Color, shop_index: int,
		footprint: float, sides: Array) -> String:
	var sides_text := ""
	for side_value in sides:
		sides_text += str(int(side_value))
	return "%s|%.2f,%.2f,%.2f,%.2f|%.2f|%s|%d|%.2f|%s" % [
		kind, lot.position.x, lot.position.y, lot.size.x, lot.size.y, height,
		colour.to_html(false), shop_index, footprint, sides_text]


static func get_pieces(key: String) -> PieceSet:
	if _pieces.has(key):
		hits += 1
		return _pieces[key]
	misses += 1
	return null


static func put(key: String, pieces: PieceSet) -> void:
	_pieces[key] = pieces


static func clear() -> void:
	_pieces.clear()
	hits = 0
	misses = 0


static func size() -> int:
	return _pieces.size()


static func stats() -> Dictionary:
	return {"entries": _pieces.size(), "hits": hits, "misses": misses}
