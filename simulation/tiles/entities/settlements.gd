extends RefCounted
const Catalog = preload("catalog.gd")
const Space = preload("space.gd")


static func wanted(d,f,active,nearby):
	if not Catalog.matches(d,f,active,nearby): return 0
	var level = 0
	for tier in d.tiers:
		if f.population >= int(tier.min): level += 1
	return level


# 每类聚落每区一个稳定编号。居民和粮仓仍属于地块，聚落不再记第二份人口。
static func evolve(region,defs,items,f,active,nearby,year,events):
	var slots = Space.occupied(items,defs)
	for id in defs:
		var d = defs[id]
		if d.kind != "settlement" or not d.get("enabled",true): continue
		var item = items.get(id,{})
		var before = item.get("level",0)
		var target = wanted(d,f,active,nearby)
		if not item and not target: continue
		var was = item.get("status","")
		var level = before
		var idle = 0 if target >= before and target else item.get("idle",0)+1
		var size = int(d.get("size",1))
		if target > before:
			var cells = Space.site_cells(region,slots,{"size":size,"overlap":d.get("overlap",[])})
			# 废墟仍保留最初的占地，重新定居无需再占一次。
			if item and before == 0:
				level = 1
				item.rebuilt = year
			elif not cells.is_empty():
				if not item:
					item = {"since":year,"founder":f.owner,"cells":PackedInt32Array()}
				item.cells.append_array(cells)
				for p in cells: slots.built[p] = id
				level += 1
			elif not item:
				continue
		elif target < before and idle > int(d.get("grace",0)):
			level -= 1
			item.cells = item.cells.slice(0,maxi(1,level)*size)
			idle = 0 if target else idle
		item.level = level
		item.idle = idle
		item.status = "ruin" if not level else ("vacant" if not f.population else ("declining" if target<level else "active"))
		item.tier = d.tiers[level-1].name if level else "遗址"
		if level != before or was != item.status:
			item.changed = year
			events.append({"type":id,"year":year,"change":item.status,"before":before,"after":level})
		items[id] = item
