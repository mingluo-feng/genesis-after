extends RefCounted
## 只解释指定帧。封页存千分数，观察、指标统一读百分数，缺失返回 null。
const UNITS = {"rain":"毫米","water":"毫米","pool":"毫米","cover":"%","fields":"%","soil":"点","road":"级",
	"canopy":"%","grass_cover":"%","trees":"生物量","grass":"生物量","timber":"份","depth":"毫米","arable":"%","flooded":"%"}


static func value(key,tile,surface,year):
	if key=="road": return tile.get("land_state",{}).get(key)
	if not surface: return null
	if key=="soil": return tile.get("land_state",{}).get(key)
	var n = surface.get(key)
	if n==null or (key=="rain" and (not year or n<0)): return null
	return n*.1 if key in ["cover","fields","canopy","grass_cover"] else n


static func vegetation(canopy,grass_cover):
	if canopy>=500: return "森林"
	if grass_cover>=200: return "草地"
	return "疏林" if canopy else "裸地"


static func inspect(frame,t,map):
	var tile = frame.get("tiles",{}).get(t,{})
	var surface = frame.get("surface",{}).get(t,{})
	var row = {"year":frame.round,"time":"年末" if frame.round else "开局",
		"surface":"水域" if map.is_water(t) else "陆地","values":{},"units":UNITS.duplicate()}
	row.label = row.surface
	if surface.has("basin") and surface.basin.after:
		row.label = "淹没区" if surface.basin.closed else "浅积水"
	if surface.has("canopy"):
		row.label = vegetation(surface.canopy,surface.grass_cover)
	for key in UNITS:
		row.values[key] = value(key,tile,surface,frame.round)
	return row
