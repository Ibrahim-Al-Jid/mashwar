class_name StreetNames
extends RefCounted
## The names on the street plates. 3.8.
##
## A Cairo junction carries a blue enamel plate with the street's name in white, and the plan asks
## for them with names generated from the seed and stored on the graph node, so the same district
## reads the same way twice and no plate points at a street that exists. The names are assembled
## from the habits Cairo street names actually follow - a person, a trade, a place, a good omen -
## rather than from a list of real streets.

## The stems a name is built from, Arabic and Latin, in the same order so the two lines on a plate
## always say the same thing.
const STEMS := [
	["النصر", "El Nasr"],
	["الجمهورية", "El Gomhoreya"],
	["الحرية", "El Horreya"],
	["السوق", "El Souq"],
	["المحطة", "El Mahatta"],
	["الترعة", "El Teraa"],
	["الجيش", "El Geish"],
	["الشهداء", "El Shohada"],
	["المدرسة", "El Madrasa"],
	["الجامع", "El Gamea"],
	["العمال", "El Ommal"],
	["الصناعة", "El Sanaa"],
	["الحديقة", "El Hadiqa"],
	["الملعب", "El Malab"],
	["البحر", "El Bahr"],
	["النيل", "El Nil"],
	["الشجرة", "El Shagara"],
	["الحدادين", "El Haddadin"],
	["النجارين", "El Naggarin"],
	["الخضار", "El Khodar"],
	["الفحامين", "El Fahhamin"],
	["السروجية", "El Srougeya"],
	["الدرب", "El Darb"],
	["الحوش", "El Hosh"],
]

## What the street is called by, by how many arms the junction has: a wide crossing is a square,
## a narrow one is a lane.
const FORMS := [
	[3, "شارع", "Street"],
	[5, "ميدان", "Square"],
]


## The name of one junction, as both scripts.
static func name_for(node_id: int, arms: int, seed_value: int) -> Dictionary:
	var h := 2166136261
	h = (h ^ node_id) * 16777619
	h = (h ^ seed_value) * 16777619
	h = h & 0x7fffffff
	var stem: Array = STEMS[h % STEMS.size()]
	var form: Array = FORMS[0]
	for entry in FORMS:
		if arms >= int(entry[0]):
			form = entry
	return {
		"ar": "%s %s" % [String(form[1]), String(stem[0])],
		"en": "%s %s" % [String(form[2]), String(stem[1])],
	}


## Write a name onto every junction of the graph. Junctions only: a plate names the street a person
## is standing on, and a shop or a home is not a street.
static func assign(graph: CityGraph, seed_value: int) -> int:
	var named := 0
	for node in graph.nodes:
		if int(node["kind"]) != CityGraph.NodeKind.JUNCTION:
			continue
		var node_id := int(node["id"])
		var name := name_for(node_id, graph.neighbours(node_id).size(), seed_value)
		var tags: Dictionary = node.get("tags", {})
		tags["street_ar"] = String(name["ar"])
		tags["street_en"] = String(name["en"])
		node["tags"] = tags
		named += 1
	return named
