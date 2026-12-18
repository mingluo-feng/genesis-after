extends RefCounted
## 只规划实收量。余粮地和缺粮地分列图的两侧，反向边只能撤销计划。

const SOURCE = -1
const SINK = -2


static func _edge(graph: Dictionary, a, b, capacity: int):
	graph[a][b] = capacity
	graph[b][a] = 0


static func _augment(graph: Dictionary) -> bool:
	var parent = {SOURCE: SOURCE}
	var queue = [SOURCE]
	var head = 0
	while head < queue.size() and not parent.has(SINK):
		var node = queue[head]
		head += 1
		for other in graph[node]:
			if graph[node][other] > 0 and not parent.has(other):
				parent[other] = node
				queue.append(other)
	if not parent.has(SINK):
		return false
	var cursor = SINK
	var amount: int = graph[parent[cursor]][cursor]
	while not is_same(cursor, SOURCE):
		amount = mini(amount, graph[parent[cursor]][cursor])
		cursor = parent[cursor]
	cursor = SINK
	while not is_same(cursor, SOURCE):
		var previous = parent[cursor]
		graph[previous][cursor] -= amount
		graph[cursor][previous] += amount
		cursor = previous
	return true


static func plan(tiles: Dictionary, rows: Dictionary, loss_percent: int) -> Array:
	if loss_percent == 100:
		return []
	var keep = 100 - loss_percent
	var graph = {SOURCE: {}, SINK: {}}
	# 插边顺序也决定等价路线的选择。所有地块编号均为字符串。
	var ids = rows.keys()
	ids.sort()
	for id in ids:
		graph[id] = {}
		var row = rows[id]
		if not row.transport or row.allocation != "max_flow":
			continue
		var surplus = row.food_before + row.harvest - row.need
		if surplus > 0:
			@warning_ignore("integer_division")
			_edge(graph, SOURCE, id, surplus * keep / 100)
		elif surplus < 0:
			_edge(graph, id, SINK, -surplus)
	for id in graph[SOURCE]:
		var near = tiles[id].near.duplicate()
		near.sort()
		for other in near:
			if graph[SINK].has(other) and rows[id].owner == rows[other].owner:
				_edge(graph, id, other, rows[other].shortage_before)
	while _augment(graph):
		pass
	# 同一粮源按累计实收反算最小发货量，拆单不会改变总损耗。
	var shipments = []
	for id in graph[SOURCE]:
		var delivered = 0
		var dispatched = 0
		for other in graph[id]:
			if is_same(other, SOURCE) or graph[other][id] == 0:
				continue
			var received = graph[other][id]
			delivered += received
			@warning_ignore("integer_division")
			var total = (delivered * 100 + keep - 1) / keep
			var sent = total - dispatched
			shipments.append({"from":id, "to":other, "sent":sent, "received":received,
				"loss":sent - received, "loss_percent":loss_percent})
			dispatched = total
	return shipments
