extends SceneTree
const Map = preload("res://map/region_world.gd")
const Deep = preload("res://map/deep_waters.gd")


func _init():
	var rules = JSON.parse_string(FileAccess.get_file_as_string("res://labs/map/regional.json"))
	for key in rules.presets.keys()+["小图"]:
		var setup = rules.presets.get(key,{"regions":40})
		var map = Map.new()
		map.build(key,int(setup.get("sea",rules.sea)),int(setup.get("hills",rules.hills)),int(setup.get("regions",rules.default_count)),rules)
		var replica = Map.new()
		assert(replica.restore(map.frozen))
		var base = map.ids.duplicate()
		var sites = map.sites(key,5,2)
		var out = Deep.attach(map)
		var again = Deep.attach(replica)
		assert(out==again and map.near==replica.near and map.ids==base and map.sites(key,5,2)==sites)
		assert(map.index.size()<=255 and not out.deep.is_empty())
		_verify(map,out)
	_lake()
	var population = {"a":{"people":{"x":250}},"b":{"people":{"x":4,"y":24}},"inland":{"people":{"y":50}}}
	var nation = {"land":population.keys()}
	var route = Deep.source(population,nation,["a","b"],{"y":true})
	assert(route.origin=="b" and route.population==28 and route.available==24 and route.groups=={"y":24})
	assert(Deep.source(population,nation,["a","b"],{}).available==0)
	assert(Deep.layout({"water_pressure":50},100).habitat>Deep.layout({"water_pressure":90},100).habitat)
	print("DEEP GEOGRAPHY PASS")
	quit()


func _verify(map,out):
	var ids = out.ids
	var count = 0
	var lo = 100
	var hi = 0
	var seen = PackedByteArray()
	seen.resize(map.SIZE)
	for t in out.deep:
		var r = map.regions[map.index[t]]
		var start = int(r.center.y)*map.W+int(r.center.x)
		var id = ids[start]
		assert(not r.coast and id==map.index[t] and r.area>0)
		var queue = PackedInt32Array([start])
		seen[start] = 1
		var head = 0
		var adjacent = {}
		while head<queue.size():
			var p = queue[head]
			head += 1
			assert(map.shore[p]>Deep.Coast.WIDTH and not map.ids[p] and Deep._inside(p))
			for step in map.CARDINAL:
				var q = p+step
				if ids[q]==id and not seen[q]:
					queue.append(q)
					seen[q] = 1
				elif ids[q] and ids[q]!=id:
					var other = map.regions[ids[q]].name
					adjacent[other] = true
					assert(t in map.near[other] and map.land[other]=="水域")
		assert(queue.size()==r.area and adjacent.size()==map.near[t].size() and adjacent.has_all(map.near[t]))
		var reachable = [t]
		var coast = false
		for next in reachable:
			for n in map.near[next]:
				if not out.deep.has(n): coast = true
				elif n not in reachable: reachable.append(n)
		assert(coast)
		var pressure = out.deep[t].water_pressure
		lo = mini(lo,pressure)
		hi = maxi(hi,pressure)
		count += r.area
		var e = {"water_heat":700,"waves":40,"salt":50}
		Deep.bottom(e,out.deep[t])
		assert(e.deep and e.water_heat<700 and e.water_pressure>=45 and e.water_pressure<=100)
	print(map.key," land=",map.frozen.locations.size()," coast=",map.index.size()-map.frozen.locations.size()-out.deep.size(),
		" deep=",out.deep.size()," pixels=",count," pressure=",lo,"..",hi)


func _lake():
	var map = Map.new()
	map.ids.resize(map.SIZE)
	map.shore.resize(map.SIZE)
	map.shore.fill(40)
	var ids = map.ids.duplicate()
	ids[map.W+1] = 1
	var center = 100*map.W+100
	for y in range(-12,13):
		for x in range(-12,13):
			if abs(x)==12 or abs(y)==12:
				var p = center+map.W*y+x
				map.ids[p] = 2
				ids[p] = 2
	var basins = Deep._basins(map,ids)
	assert(basins.size()==1 and center not in basins[0])
