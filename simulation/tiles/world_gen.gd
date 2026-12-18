extends RefCounted
## 开局按已勾选类型分配地形。相同种子下，取消一种类型只重抽原先属于该类型的位置。

static func draft(catalog: Dictionary, enabled: Array, world_seed: int, width: int, height: int) -> Dictionary:
	if enabled.is_empty() or width < 1 or height < 1:
		return {"ok":false, "error":"至少勾选一种地块类型。"}
	var templates = {}
	for id in enabled:
		if not id is String or not catalog.has(id):
			return {"ok":false, "error":"未知的地块类型"}
		templates[id] = catalog[id].duplicate(true)
	var types = templates.keys()
	types.sort()
	var tiles = {}
	for y in height:
		for x in width:
			var cell = "%d-%d" % [x,y]
			var best = ""
			var chosen = ""
			for id in types:
				var score = ("%d/%s/%s" % [world_seed,cell,id]).sha256_text()
				if score > best:
					best = score
					chosen = id
			var near = []
			for direction in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
				var p = Vector2i(x,y) + direction
				if p.x >= 0 and p.x < width and p.y >= 0 and p.y < height:
					near.append("%d-%d" % [p.x,p.y])
			tiles[cell] = {"land_template":chosen, "near":near, "owner":"demo", "people":{"resident":4}, "materials":24}
	var generation = {"enabled":types,"seed":world_seed,"width":width,"height":height}
	return {"ok":true, "config":{"land_templates":templates,
		"state":{"tile_generation":generation,"tiles":tiles}}}
