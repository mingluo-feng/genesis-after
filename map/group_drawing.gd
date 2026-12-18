extends RefCounted
## 分组方案中的定稿轮廓。像素、中心、共边和实例面积独立校验，不保存生成它们的算法。
const P = preload("partition.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")


static func signature(plan,key):
	var rows = []
	for row in plan.rows:
		var copy = row.duplicate()
		copy.erase("name")
		copy.erase("note")
		rows.append(copy)
	var layout = plan.get("layout",{}).duplicate(true)
	for z in layout.get("zones",[]): z.erase("name")
	var values = [key,plan.total,plan.axis,plan.order,rows,layout]
	return JSON.stringify(JSON.parse_string(JSON.stringify(values,"",true,true)),"",true).sha256_text()


static func active(plan,key):
	return plan.has("drawing") and not plan.get("distribution",[]).any(func(r):return r.enabled) and plan.drawing.signature==signature(plan,key)


static func problem(plan,known):
	if plan.has("labels"):
		if not plan.labels is Array or plan.labels.size()>255: return "地区编号列表无效"
		var names = {}
		for i in plan.labels.size():
			var t = plan.labels[i]
			if not t is String or not t or t.length()>40 or t.strip_escapes()!=t or names.has(t): return "地区编号无效或重复"
			if t.begins_with("区") and t.substr(1).is_valid_int() and t!="区%03d" % (i+1): return "地区编号冲突"
			names[t] = true
	if not plan.has("drawing"): return ""
	var d = plan.drawing
	if not d is Dictionary or not d.get("signature") is String or not d.get("pixels") is String or d.pixels.length()>P.SIZE*2: return "分区图无效"
	if not d.get("pieces") is Array or not d.pieces or d.pieces.size()>255: return "分区图数量无效"
	for piece in d.pieces:
		if not piece is Array or piece.size()!=3 or not piece[0] is String or not Types.whole(piece[1],1,P.SIZE) or not Types.whole(piece[2],0,P.SIZE-1): return "分区图面积或中心无效"
	if not d.get("links") is Array or d.links.size()>32385: return "分区图邻接无效"
	for edge in d.links:
		if not Types.whole(edge,257,65535) or int(edge)/256>=int(edge)%256 or int(edge)%256>d.pieces.size(): return "分区图连接无效"
	return ""


static func slots(plan,result):
	var groups = {}
	for row in result.rows: groups[row.id] = row
	var out = []
	var counts = result.counts.duplicate()
	var areas = {}
	for i in result.rows.size(): areas[result.rows[i].id] = result.pixels[i]
	for piece in plan.drawing.pieces:
		var id = piece[0]
		if not groups.has(id): return []
		areas[id]-=int(piece[1])
		counts[id]-=1
		out.append({"row":groups[id],"pixels":int(piece[1]),"anchor":int(piece[2]),"rank":out.size()})
	for id in groups:
		if areas[id] or counts[id]: return []
	return out


static func measure(d,items):
	var ids = Marshalls.base64_to_raw(d.pixels).decompress_dynamic(P.SIZE,FileAccess.COMPRESSION_DEFLATE)
	var anchors = PackedInt32Array(items.map(func(s):return s.anchor))
	var space = P.measure(ids,anchors)
	if space.has("error"): return space
	for i in items.size():
		if space.areas[i+1]!=items[i].pixels: return {"error":"分区图与地块面积不符"}
	space.rule_edges = {}
	for edge in d.links: space.rule_edges[int(edge)] = true
	return space
