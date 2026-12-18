extends SceneTree

const Geo = preload("res://map/geography.gd")
const RegionWorld = preload("res://map/region_world.gd")


func _initialize():
	call_deferred("_run")


func _run():
	var original
	for spec in [["云海",0,58,60],["岛屿",14,85,40],["高原",-14,35,120],["苍原",2,36,240],["云海",0,58,60]]:
		var start = Time.get_ticks_msec()
		var m = Geo.new()
		m.generate(spec[0],spec[1],spec[2],spec[3])
		var geography = m.ids.duplicate()
		for number in [0,1,3,17,spec[3]+1,7]:
			m.settle(number)
			var expected = mini(number,spec[3])
			assert(m.capitals.size() == expected)
			assert(m.ids == geography)
			if not expected:
				assert(m.claims.is_empty())
			for i in expected:
				assert(m.capitals[i] > 0 and m.claims[i] == Vector2i(m.capitals[i],i))
		print(spec[0],": ",Time.get_ticks_msec()-start,"ms land=",m.land_count," regions=",m.regions.size()-1," claims=",m.claims.size())
		assert(m.regions.size()-1 == spec[3])
		var claimed = {}
		for claim in m.claims:
			assert(not claimed.has(claim.x))
			claimed[claim.x] = claim.y
		var total = 0
		for id in range(1,m.regions.size()):
			var r = m.regions[id]
			assert(r.area > 0 and m.ids[int(r.center.y)*Geo.W + int(r.center.x)] == id)
			for n in r.near:
				assert(id in m.regions[n].near)
			total += r.area
		assert(total == m.land_count)
		for i in Geo.SIZE:
			assert((m.ids[i] > 0) == (m.elevation[i] > 0))
			if m.ids[i]:
				var n = m.downstream[i]
				assert(n >= 0 and (not m.ids[n] or m.flow[n] > m.flow[i]))
		if not original:
			original = m
		elif spec[0] == original.key:
			assert(original.ids == m.ids and original.claims == m.claims and original.flow == m.flow)
	for spec in [["云海",0,58,160],["岛屿",14,85,40],["高原",-14,35,240]]:
		_check_tiles(spec)
	print("MAP LAB PASS")
	quit()


func _check_tiles(spec):
	var rules = JSON.parse_string(FileAccess.get_file_as_string(preload("res://game/game_files.gd").atlas())).world_maps.regional
	var map = RegionWorld.new()
	map.build(spec[0],spec[1],spec[2],spec[3],rules)
	var original = map.natural_world()
	assert(original.ok and original.state.tiles.size() == spec[3])
	var tiles = original.state.tiles
	var river_count = 0
	var multiple = 0
	for i in map.SIZE:
		var id = map.ids[i]
		if id and map.flow[i] >= map.RIVER_FLOW and map.ids[map.downstream[i]] != id:
			var channel = tiles[map.regions[id].name].nature.channels[i]
			assert(channel.weight == map.flow[i])
			river_count += 1
	for t in tiles:
		var n = tiles[t].nature
		assert(tiles[t].near == map.near[t] and n.area == map.regions[map.index[t]].area)
		var targets = {}
		for p in n.channels:
			var edge = n.channels[p]
			var q = map.downstream[p]
			assert(map.ids[p] == map.index[t] and map.ids[q] != map.index[t])
			if not map.ids[q]:
				assert(edge.to == "" and edge.next == -1)
			else:
				assert(map.index[edge.to] == map.ids[q])
				while map.ids[map.downstream[q]] == map.ids[q]:
					q = map.downstream[q]
				assert(q == edge.next and map.flow[q] > map.flow[p])
				assert(tiles[edge.to].nature.channels.has(q))
			if edge.weight >= map.RIVER_FLOW:
				targets[edge.to] = true
		multiple += int(targets.size() > 1)
	var restored = RegionWorld.new()
	var ok = restored.restore(map.frozen)
	assert(ok and restored.natural_world().state == original.state)
	_check_names(map,restored)
	var frame = RegionWorld.Nature.run(original.state,{"ecology":true})
	var next = frame.state.duplicate(true)
	next.year += 1
	var second = RegionWorld.Nature.run(next,{"ecology":true})
	assert(frame.ok and second.ok and frame.world.after == second.world.before)
	if spec[0] == "云海":
		assert(multiple == 26)
		var only = tiles["霜丘"].nature.channels.values()
		assert(only.all(func(edge):return edge.to == "千岬"))
		# 金丘流向两地，同一目的地可能有多个过界像素。分别核对汇合前后水量。
		var flooded = original.state.duplicate(true)
		flooded.tiles["金丘"].nature.pool = 1000000
		var wet = RegionWorld.Nature.run(flooded,{"rain_percent":0})
		var row = wet.local["金丘"]
		var targets = {"金湾":0,"霜丘":0}
		var arrivals = {}
		var total = 0
		for p in row.flows:
			var flow = row.flows[p]
			var next_pixel = tiles["金丘"].nature.channels[p].next
			targets[flow.to] += flow.water
			arrivals[next_pixel] = arrivals.get(next_pixel,0) + flow.water
			total += flow.water
		for dest in targets:
			assert(targets[dest] > 0 and wet.local[dest].incoming == targets[dest] and wet.local[dest].runoff == 0)
			for pixel in wet.state.tiles[dest].nature.transit:
				assert(arrivals[pixel] == wet.state.tiles[dest].nature.transit[pixel])
		assert(total == row.runoff)
		wet.state.year += 1
		var after = RegionWorld.Nature.run(wet.state,{"rain_percent":0})
		var received = 0
		for dest in targets:
			for flow in after.local[dest].flows.values():
				if flow.to == "千岬":
					received += flow.water
		assert(after.local["霜丘"].runoff > 0 and after.local["千岬"].incoming == received)
	print(spec[0]," river crossings=",river_count," multiple destinations=",multiple)


func _check_names(map,restored):
	var labels = preload("res://map/landmarks.gd").new()
	var state = map.rng.state
	labels.build(map)
	assert(map.rng.state == state)
	var seen = {}
	var features = labels.features.duplicate(true)
	var ocean = 0
	for feature in features:
		assert(not seen.has(feature.name))
		seen[feature.name] = true
		match feature.kind:
			"河":
				for j in feature.path.size():
					var p = feature.path[j]
					assert(map.ids[p] and map.flow[p] >= map.RIVER_FLOW)
					if j: assert(map.downstream[p] == feature.path[j-1])
					else: assert(not map.ids[map.downstream[p]])
			"山脉":
				for p in feature.path:
					assert(map.elevation[p] > .47)
			_:
				assert(not map.ids[feature.anchor])
				if feature.kind == "洋": ocean += 1
	assert(ocean == 1)
	labels.build(restored)
	assert(labels.features == features)
