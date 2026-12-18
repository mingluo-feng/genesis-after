extends RefCounted
## 地形只聚合一次。指数均是世界生成量，不把未标定的地图高度当作真实海拔。
const Deep = preload("res://map/deep_waters.gd")
var deep
var lakes
var seed
var base = {}


func _init(map,surface):
	seed = map.key
	deep = map.deep
	lakes = map.lakes
	for t in surface.state.tiles:
		var n = surface.state.tiles[t].nature
		var pressure = 100-roundi(n.height*.06)
		base[t] = {"sea":false,"height":n.height,"slope":n.slope,"pressure":pressure,
			"oxygen":pressure,"coast":n.coast}
	base.merge(sea_base(map))


static func sea_base(map):
	if not map.frozen.has("waters"): return {}
	var result = {}
	var waters = {}
	for t in map.index:
		if map.land[t] != "水域": continue
		waters[map.index[t]] = {"name":t,"count":0,"depth":0.0,"heat":0.0,"wet":0.0,"shore":0}
	for i in map.SIZE:
		var id = map.district_ids[i]
		if not waters.has(id): continue
		var r = waters[id]
		r.count += 1
		r.depth += maxf(0,-map.elevation[i])
		r.heat += map.heat[i]
		r.wet += map.rain[i]
		r.shore += map.shore[i]
	for r in waters.values():
		var depth = roundi(1000.0*r.depth/r.count)
		result[r.name] = {"sea":true,"depth":depth,"water_pressure":roundi(depth*.1),
			"heat":roundi(1000*r.heat/r.count),"wet":roundi(1000*r.wet/r.count),
			"exposure":mini(100,roundi(7.0*r.shore/r.count)),"oxygen":100,"pressure":100}
	return result


func forecast(surface):
	var out = {}
	for t in base:
		var b = base[t]
		var year = surface.state.year
		var wind = ("%s/%d/wind/%s" % [seed,year,t]).sha256_text().left(6).hex_to_int()%101
		var e = b.duplicate()
		e.wind = wind
		if b.sea:
			var weather = surface.law_system.weather[t]
			e.rain = weather.rain
			e.heat = weather.heat
			e.waves = clampi(roundi(.65*wind+.35*b.exposure),0,100)
			e.water_heat = clampi(roundi(b.heat*.65+weather.heat*.35-b.depth*.18),0,1000)
			e.salt = 0 if lakes.has(t) else clampi(roundi(68+b.exposure*.20-weather.rain*.026),0,100)
			e.dissolved = clampi(roundi(95-.050*e.water_heat+.24*e.waves-.025*b.depth),0,100)
			e.humidity = clampi(65+roundi(e.rain*.03),0,100)
			if deep.has(t): Deep.bottom(e,deep[t])
		else:
			var row = surface.forecast.local[t]
			var place = surface.forecast.state.tiles[t]
			var n = place.nature
			e.heat = row.heat
			e.rain = roundi(row.rain/float(n.area))
			e.soil = place.land_state.soil
			e.water = roundi(n.water/float(n.area))
			e.cover = n.cover
			if place.has("basin"):
				e["地块/积水深度"] = roundi(place.basin.depth)
				e.inundated = place.basin.closed
			if n.has("trees"):
				e["地块/林冠千分比"] = n.canopy
				e["地块/草被千分比"] = n.grass_cover
			e.humidity = clampi(roundi(e.rain*.05+minf(40,e.water*.25)),0,100)
		out[t] = e
	return out
