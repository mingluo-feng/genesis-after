extends RefCounted
## 地理采样和地区划分供世界模拟和地图实验场共用。
const W = 480
const H = 300
const SIZE = W * H
const RIVER_FLOW = 360
const CARDINAL = [-1, 1, -W, W]
const AROUND = [-1, 1, -W, W, -W-1, -W+1, W-1, W+1]
const FIRST = "云鹤鹭松寒赤青岚北苍南金白碧霜晴月枫丹灵雾榆长澄落星沧雨千龙"
const LAST = "陵谷津渡岭川原港野溪泽崖浦屿峰岬林关湾丘"
var key: String
var elevation := PackedFloat32Array()
var rain := PackedFloat32Array()
var heat := PackedFloat32Array()
var shore := PackedFloat32Array()
var downstream := PackedInt32Array()
var flow := PackedInt32Array()
var fill_depth := PackedFloat32Array()
var ids := PackedByteArray()
var regions: Array = [null] # 0 留给海、湖
var capitals: Array[int] = []
var claims: Array[Vector2i] = []
var terrain_image: Image
var land_count := 0
var rng := RandomNumberGenerator.new()


static func point(i: int) -> Vector2:
	return Vector2(i % W, i / W) + Vector2(0.5, 0.5)


func _noise(tag: String, frequency: float, octaves: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.seed = (key + tag).hash()
	n.frequency = frequency
	n.fractal_octaves = octaves
	return n


func generate(seed_text: String, sea: int, hills: int, count: int, relief={}):
	key = seed_text
	rng.seed = key.hash()
	elevation.resize(SIZE)
	heat.resize(SIZE)
	rain.resize(SIZE)
	shore.resize(SIZE)
	downstream.resize(SIZE)
	downstream.fill(-1)
	flow.resize(SIZE)
	ids.resize(SIZE)
	_shape(sea,hills,relief)
	var islands = _components()
	# 每座保留的岛都要有地区编号。群岛过多时按面积保留最大的岛。
	if relief and islands.size()>count:
		islands.sort_custom(func(a,b): return a[0]<b[0] if a.size()==b.size() else a.size()>b.size())
		while islands.size()>count:
			for p in islands.pop_back(): elevation[p] = -0.018
	_hydrology()
	_divide(islands,count,not relief.is_empty())
	_pack()


# 编辑器的低分辨率预览与正式地形共用同一组噪声和坐标。
func _shape(sea: int, hills: int, relief={}, stride=1):
	var extent = relief.get("extent",77)/100.0
	var roughness = relief.get("roughness",55)/100.0
	var twist = relief.get("warp",100)/100.0
	var moisture = relief.get("rain",51)/100.0
	var temperature = relief.get("heat",84)/100.0
	var belt = relief.get("belt",65)/100.0
	var ground = _noise("/ground", 0.009/(relief.get("scale",100)/100.0), 5)
	var folds = _noise("/folds", 0.013, 4)
	var wet = _noise("/rain", 0.018/(relief.get("climate",100)/100.0), 4)
	var warp = _noise("/warp", 0.007, 3)
	var crags = _noise("/spine", 0.008/(relief.get("ridges",100)/100.0), 3)
	for y in range(0,H,stride):
		for x in range(0,W,stride):
			var i = x+y*W
			var u = x + 49.0 * twist * warp.get_noise_2d(x,y)
			var v = y + 37.0 * twist * warp.get_noise_2d(y,-x)
			var r = Vector2((u-W*0.5)/(W*0.5), (v-H*0.5)/(H*0.5)).length()
			var rim = minf(minf(x,W-1-x), minf(y,H-1-y))
			var h = extent - r + roughness*ground.get_noise_2d(x,y) + 0.10*folds.get_noise_2d(u,v) - sea*0.01
			h = minf(h, (rim-7.0)*0.014)
			var ridge = maxf(0.0,1.0-absf(crags.get_noise_2d(u,v))*3.4)
			var peaks = ridge*ridge * (0.74 + folds.get_noise_2d(x,y)*0.55)
			h = h*0.49 + smoothstep(0,0.15,h) * peaks * (hills/65.0)
			elevation[i] = clampf(h,-0.95,1.0)
			rain[i] = clampf(moisture+wet.get_noise_2d(x,y)*0.82,0,1)
			heat[i] = clampf(temperature - absf(v/H-belt)*0.78 - maxf(h,0.0)*0.58,0,1)


func _components() -> Array:
	# 每个保留的岛至少有一个地区，滤去单像素礁石。
	var result = []
	var visited = PackedByteArray()
	visited.resize(SIZE)
	for i in SIZE:
		if visited[i] or elevation[i] <= 0:
			continue
		var cells = PackedInt32Array([i])
		visited[i] = 1
		var head = 0
		while head < cells.size():
			var p = cells[head]
			head += 1
			for d in CARDINAL:
				var n = p+d
				if not visited[n] and elevation[n] > 0:
					visited[n] = 1
					cells.append(n)
		if cells.size() < 28:
			for p in cells:
				elevation[p] = -0.018
		else:
			result.append(cells)
	return result


func _hydrology():
	# 从海边向高处漫灌，先出队的采样点作为下游。洼地经最低出口排水，
	# 栈逆序累加汇水量，河道不会绕圈。高度离散为 1024 档。
	var queue = []
	fill_depth.resize(SIZE)
	for k in 1025:
		queue.append([])
	var order = PackedInt32Array()
	for i in SIZE:
		if elevation[i] <= 0:
			continue
		land_count += 1
		flow[i] = 1+int(rain[i]*3)
		for d in CARDINAL:
			if elevation[i+d] <= 0:
				downstream[i] = i+d
				queue[int(elevation[i]*1024)].append(i)
				break
	for level in queue.size():
		var batch = queue[level]
		var cursor = 0
		while cursor < batch.size():
			var p = batch[cursor]
			cursor += 1
			fill_depth[p] = maxf(0.0, level / 1024.0 - elevation[p])
			order.append(p)
			for d in AROUND:
				var n = p+d
				if elevation[n] <= 0 or downstream[n] != -1:
					continue
				downstream[n] = p
				queue[maxi(level,int(elevation[n]*1024))].append(n)
	for k in range(order.size()-1,-1,-1):
		var p = order[k]
		flow[downstream[p]] += flow[p]
	# 双向距离变换，沿岸等距线和浅海色带共用。
	for i in SIZE:
		shore[i] = 40 if elevation[i] <= 0 else 0
	for step in [1,-1]:
		for y in range(1,H-1):
			for x in range(1,W-1):
				var i = x+y*W if step == 1 else SIZE-1-(x+y*W)
				if shore[i] == 0:
					continue
				shore[i] = minf(shore[i],minf(shore[i-step],shore[i-step*W])+1)
				shore[i] = minf(shore[i],minf(shore[i-step*(W-1)],shore[i-step*(W+1)])+1.4142)


func _region_name(id: int) -> String:
	var n = (id*173 + key.hash()%600)%600
	return FIRST[n%30] + LAST[n/30]


func _divide(islands: Array, target: int, custom=false):
	var centers: Array[int] = []
	var pool: Array[int] = []
	for cells in islands:
		centers.append(cells[cells.size()/2])
		for k in maxi(1, int(cells.size()/16)):
			pool.append(cells[rng.randi_range(0,cells.size()-1)])
	# 极小岛屿组合仍须为每个陆地区提供不同的中心点。
	if custom and pool.size()<target*2:
		pool.clear()
		for cells in islands:
			for p in cells: pool.append(p)
	var distances = PackedFloat32Array()
	distances.resize(pool.size())
	distances.fill(INF)
	var processed = 0
	while centers.size() < target:
		var best = -1.0
		var next = -1
		for j in pool.size():
			var p = point(pool[j])
			for k in range(processed,centers.size()):
				distances[j] = minf(distances[j],p.distance_squared_to(point(centers[k])))
			var rating = distances[j]*(0.8+rain[pool[j]]*0.4)
			if rating > best:
				next = pool[j]
				best = rating
		if best <= 0:
			break
		processed = centers.size()
		centers.append(next)
	# 正整数边代价，按累计代价分桶的多源 Dijkstra。
	var buckets = [[]]
	var cost = PackedInt32Array()
	cost.resize(SIZE)
	cost.fill(2147483647)
	for p in centers:
		var id = regions.size()
		ids[p] = id
		cost[p] = 0
		buckets[0].append(p)
		_add_region(_region_name(id),p)
	var level = 0
	while level < buckets.size():
		for p in buckets[level]:
			if cost[p] != level:
				continue
			for d in CARDINAL:
				var n = p+d
				if elevation[n] <= 0 or cost[n] <= level:
					continue
				var score = level + 4 + int(absf(elevation[n]-elevation[p])*49.0) + int(elevation[n]*5)
				if flow[n] > 350:
					score += 10
				if score < cost[n]:
					ids[n] = ids[p]
					cost[n] = score
					while buckets.size() <= score:
						buckets.append([])
					buckets[score].append(n)
		level += 1
	_summarize()


func _add_region(title: String,p: int):
	regions.append({"name":title,"center":point(p),"area":0,"near":[],
		"coast":false,"river":false,"mountain":0,"forest":0,"temp":0.0,"wet":0.0,
		"height_sum":0.0,"depth_sum":0.0,"fall_sum":0.0})


func _summarize():
	for i in SIZE:
		if not ids[i]:
			continue
		var region = regions[ids[i]]
		region.area += 1
		region.wet += rain[i]
		region.temp += heat[i]
		region.river = region.river or flow[i] >= RIVER_FLOW
		region.height_sum += elevation[i]
		region.depth_sum += fill_depth[i]
		region.fall_sum += maxf(0.0, elevation[i] - maxf(0.0, elevation[downstream[i]]))
		if elevation[i] > 0.47:
			region.mountain += 1
		elif rain[i] > 0.56:
			region.forest += 1
		for d in CARDINAL:
			var other = ids[i+d]
			if not other:
				region.coast = true
			elif other != ids[i] and not region.near.has(other):
				region.near.append(other)


func settle(count: int):
	# 国家数只改变演示归属，地理与分区始终不变。
	capitals.clear()
	claims.clear()
	count = clampi(count,0,regions.size()-1)
	var owner = {}
	var queues = []
	for c in count:
		var best = -1.0
		var chosen = 0
		for i in range(1,regions.size()):
			var r = regions[i]
			if owner.has(i):
				continue
			var score = 0.6 + r.wet/r.area*0.4 - 0.3*r.mountain/r.area
			# 小地图可用腹地较少，半岛和独岛也可以作为备选。
			if r.near.size() < 2:
				score *= 0.1
			if c == 0 and r.coast:
				score += 0.2
			var distance = 180.0
			for j in capitals:
				distance = minf(distance,r.center.distance_to(regions[j].center))
			score *= distance * minf(1.0,r.area*regions.size()/land_count)
			if score > best:
				best = score
				chosen = i
		capitals.append(chosen)
		claims.append(Vector2i(chosen,c))
		owner[chosen] = c
		queues.append(regions[chosen].near.duplicate())
	var active = true
	while active:
		active = false
		for c in count:
			var queue = queues[c]
			while not queue.is_empty():
				var next = queue.pop_front()
				if owner.has(next):
					continue
				owner[next] = c
				active = true
				queue.append_array(regions[next].near)
				claims.append(Vector2i(next,c))
				break


func _pack():
	var bytes = PackedByteArray()
	bytes.resize(SIZE*4)
	for i in SIZE:
		bytes[4*i] = clampi(128+roundi(elevation[i]*126),0,255)
		bytes[4*i+1] = roundi(rain[i]*255)
		bytes[4*i+2] = roundi(heat[i]*255)
		bytes[4*i+3] = roundi(shore[i]*6)
	terrain_image = Image.create_from_data(W,H,false,Image.FORMAT_RGBA8,bytes)
