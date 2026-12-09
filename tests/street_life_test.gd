extends SceneTree
## Cars and people: thirty cars and sixty people running ten minutes of game time, following the
## half-hour curve, without deadlock or pile-up.
##   godot --headless --path . --script res://tests/street_life_test.gd

const TEN_MINUTES_S := 600.0

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== street life test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	check(life.setup(city, target, "ain_shams"), "the street life builds against a generated city")
	var street := life.street

	# The morning rush asks for thirty cars and sixty people. A car refused a node that already
	# holds one waits for the next tick, so the street fills over a second rather than in the same
	# instant - and it does fill.
	life.clock.set_minutes(480.0)
	street.tick(0.0, life.clock.minutes)
	var first_tick := street.car_count()
	for i in 10:
		street.step(street.step_seconds)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 30, "the morning rush puts 30 cars in the street (%d after one tick, %d a second later)" % [first_tick, street.car_count()])
	check(first_tick >= 27, "and the first tick already has almost all of them (%d)" % first_tick)
	check(street.people_count() == 60, "the morning rush puts 60 people on the pavement (%d)" % street.people_count())

	var started := Time.get_ticks_msec()
	var steps := int(TEN_MINUTES_S / street.step_seconds)
	for i in steps:
		street.step(street.step_seconds)
	var elapsed := Time.get_ticks_msec() - started
	print("      %d steps of %.2f s in %d ms" % [steps, street.step_seconds, elapsed])

	# No pile-up: nothing overlaps anything else.
	var closest := INF
	for i in street.cars.size():
		for j in range(i + 1, street.cars.size()):
			closest = minf(closest, street.cars[i].pos.distance_to(street.cars[j].pos))
	check(closest > 2.0, "no two cars are inside each other after ten minutes (closest %.1f m)" % closest)

	# No deadlock: every car got somewhere, and none sat still for long.
	var slowest := INF
	var worst_stop := 0.0
	for car in street.cars:
		slowest = minf(slowest, car.travelled)
		worst_stop = maxf(worst_stop, car.worst_stop_s)
	check(slowest > 120.0, "every car covered at least 120 m in ten minutes (worst %.0f m)" % slowest)
	check(worst_stop < 40.0, "no car was stopped for more than 40 s (worst %.1f s)" % worst_stop)
	check(street.stalls <= 5, "at most a handful of cars could not find a route out (%d)" % street.stalls)

	# People walk on the pavement and leave it only to cross, at a junction.
	var off_pavement := 0
	var slowest_walker := INF
	for person in street.people:
		slowest_walker = minf(slowest_walker, person.travelled)
		if person.crossing():
			continue
		if person.distance_from_centreline() < 2.9:
			off_pavement += 1
	check(off_pavement == 0, "no pedestrian is in the carriageway unless they are crossing it (%d were)" % off_pavement)
	check(slowest_walker > 40.0, "every pedestrian covered at least 40 m in ten minutes (worst %.0f m)" % slowest_walker)
	# A car is never put where a body already stands: the node is refused and the car waits, and
	# no car ever appears touching another one.
	check(street.spawn_refusals > 0, "a car was refused a node that already held one (%d refusals)" % street.spawn_refusals)
	check(street.spawn_overlaps == 0, "and no car appeared touching another car (%d did)" % street.spawn_overlaps)
	check(street.crossings_made() > 0, "people cross the street at the junctions (%d crossings in ten minutes)" % street.crossings_made())
	check(street.crossings_unmarked() == 0, "and never anywhere but a junction (%d did)" % street.crossings_unmarked())


	# The quiet hours: a tenth of the traffic, and the director follows it down.
	life.clock.set_minutes(180.0)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 3, "03:00 leaves 3 cars in the street (%d)" % street.car_count())
	check(street.people_count() == 4, "03:00 leaves 4 people on the pavement (%d)" % street.people_count())

	# And back up again for the evening rush.
	life.clock.set_minutes(1080.0)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 30, "18:00 fills the street again (%d)" % street.car_count())

	check(street.draw_calls() == street.kind_ids().size() + 1, "one draw call per kind of vehicle and one for the crowd (%d)" % street.draw_calls())
	check(street.triangles() > 0 and street.triangles() <= 8000, "and the traffic on the road is inside its triangle budget (%d)" % street.triangles())

	# The ring: an agent far from the player is recycled rather than kept alive.
	target.position = Vector3(spawn.x + 900.0, 0.0, spawn.y + 900.0)
	street.tick(0.0, life.clock.minutes)
	check(street.despawns > 0, "agents outside the ring are despawned (%d)" % street.despawns)

	# The store: the street takes its agents from the pool and gives them back, rather than
	# building one every time one appears. The count of objects built is what proves it: the
	# street has spawned hundreds of agents by now and has never needed more objects than the
	# most that stood in it at once.
	var pool := street.pool
	check(pool != null, "the street draws its agents from a pool")
	if pool != null:
		check(pool.allocated <= 90, "the store built no more than the street holds at peak (%d built, peak %d)" % [pool.allocated, pool.peak])
		check(pool.allocated < street.spawns, "the street took agents from the store rather than building one per spawn (%d built, %d spawns)" % [pool.allocated, street.spawns])
		check(pool.reused > 0, "and the store handed the same objects out again (%d reused)" % pool.reused)
		check(pool.released > 0, "and took them back when they left the ring (%d taken back)" % pool.released)
		check(pool.over_budget == 0, "every frame was inside the agent budget (%d over)" % pool.over_budget)
		# The cap is on what an instance costs, so the pool's numbers are the meshes the street
		# actually built, not the conservative default it falls back to.
		var heaviest := 0
		for id in street.kind_ids():
			var mesh: Mesh = street.kind_mesh(String(id))
			heaviest = maxi(heaviest, mesh.get_faces().size() / 3)
		check(pool.car_triangles == heaviest, "the pool caps on the heaviest body the street built (%d of %d)" % [pool.car_triangles, heaviest])
		check(pool.person_triangles == 36, "and on the person's three boxes (%d triangles)" % pool.person_triangles)
		print("      %d objects built, %d reused, %d taken back, %d spawns" % [pool.allocated, pool.reused, pool.released, street.spawns])

	# Every kind carries its own body. Two kinds share a silhouette only when they are the same
	# vehicle (a taxi is a saloon); every other pair has to read differently at the distance the
	# camera sits, which means a different number of parts or a different height or width for its
	# length, not one box at two sizes.
	var bodies := {"car": "saloon", "taxi": "saloon", "microbus": "van", "tuk_tuk": "tuk",
		"motorcycle": "bike", "bicycle": "bike", "pickup": "pickup", "lorry": "lorry", "bus": "bus"}
	var shape := {}
	for id in street.kind_ids():
		var mesh: Mesh = street.kind_mesh(String(id))
		var size := mesh.get_aabb().size
		var verts := (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		shape[String(id)] = {"parts": int(verts / 24), "tall": size.y / size.z, "wide": size.x / size.z}
		check(size.x > 0.0 and size.y > 0.0 and size.z > 0.0, "%s is a body with a size (%s)" % [id, str(size)])
	var alike: Array = []
	var twins: Array = []
	var ids: Array = shape.keys()
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			var first: Dictionary = shape[ids[a]]
			var second: Dictionary = shape[ids[b]]
			var differs := int(first["parts"]) != int(second["parts"]) \
				or absf(float(first["tall"]) - float(second["tall"])) > 0.02 \
				or absf(float(first["wide"]) - float(second["wide"])) > 0.02
			var same_body := String(bodies.get(ids[a], ids[a])) == String(bodies.get(ids[b], ids[b]))
			if same_body and not differs:
				twins.append("%s/%s" % [ids[a], ids[b]])
			elif not same_body and not differs:
				alike.append("%s/%s" % [ids[a], ids[b]])
	check(alike.is_empty(), "no two kinds of vehicle read as the same box (%s)" % str(alike))
	check(twins.size() <= 2, "and the only shared bodies are the ones that are the same vehicle (%s)" % str(twins))

	# A crossing with a light: the person stands at the kerb while it is against them, on the
	# pavement, and walks across when it turns.
	var walker := _crossing_walker(city["graph"])
	check(walker != null, "a person can be put on a route that passes a junction")
	if walker != null:
		walker.light_query = func(_node: int) -> bool: return false
		var at_kerb := false
		for i in 4000:
			walker.advance(0.2)
			if walker.waiting():
				at_kerb = true
				break
		check(at_kerb, "with the light against them a person stops at the kerb")
		check(walker.distance_from_centreline() >= 2.9, "and waits on the pavement, not in the road (%.1f m off the centreline)" % walker.distance_from_centreline())
		check(walker.crossings_made == 0, "and does not cross on a red (%d crossings)" % walker.crossings_made)
		var waited_before := walker.waited_s
		walker.advance(0.2)
		walker.advance(0.2)
		check(walker.waited_s > waited_before, "the wait is counted while it lasts (%.1f s)" % walker.waited_s)
		check(walker.side == 1, "and the person has not changed pavement yet")
		walker.light_query = func(_node: int) -> bool: return true
		var guard := 0
		while walker.crossings_made == 0 and guard < 400:
			walker.advance(0.1)
			guard += 1
		check(walker.crossings_made == 1, "when the light turns for them they cross (%d crossings)" % walker.crossings_made)
		check(walker.side == -1, "and end on the other pavement (side %d)" % walker.side)
		check(not walker.crossing() and not walker.waiting(), "and are walking on again")

	print("== street life test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## A person on a route whose first junction is a crossing: start at a junction, walk one street to
## a junction of three arms or more, and plan on past it.
func _crossing_walker(graph: CityGraph) -> PedestrianAgent:
	var junctions := graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	for start in junctions:
		if graph.neighbours(start).size() < 2:
			continue
		for mid in graph.neighbours(start):
			if graph.neighbours(mid).size() < 3:
				continue
			var far := -1
			for candidate in graph.neighbours(mid):
				if candidate != start:
					far = candidate
					break
			if far < 0:
				continue
			var walker := PedestrianAgent.new()
			walker.setup(graph, start, far, 9001, 0.9, 1.3, 1, 1.0)
			if walker.route.size() >= 3 and not walker.needs_destination:
				return walker
	return null
