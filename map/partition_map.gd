extends RefCounted
## 分区结果与地区世界之间的转换。地块资料在空间划分完成后才投影到地表。
const P = preload("partition.gd")
const Generator = preload("tile_generator.gd")
const Types = Generator.Types
const Geo = P.Geo


static func prepare(m,key,count,rules,recipe):
	if rules.has("grouped"):
		m.shape_error = Generator.problem(recipe)
		if m.shape_error: return
		if not recipe.has("groups") or count!=recipe.groups.total:
			m.shape_error = "请检查生成分组与地块总数"
			return
		var resolved = Generator.Groups.instances(recipe.groups,recipe.types,key)
		if resolved.has("error"):
			m.shape_error = resolved.error
			return
		var space = preload("group_space.gd").new().build(key,recipe.groups,resolved.slots,recipe.types)
		if space.has("error"):
			m.shape_error = space.error
			return
		if space.has("checks") and space.checks.error:
			m.partition_space = space
			m.shape_error = space.checks.error
			return
		m.key = key
		m.partition_rules = rules.duplicate(true)
		_install(m,space,resolved.biomes)
		var names = Types.Names.generate(m,{})
		if names: m.frozen.place_names = names
		return
	var selected = {}
	if Generator.can_preselect(recipe):
		selected = Generator.preselect(key,count,recipe)
		if selected.has("error"):
			m.shape_error = selected.error
			return
	build(m,key,count,rules,selected)


static func build(m,key,count,rules,biomes={},overrides={},previous=null):
	m.key = key
	m.partition_rules = rules.duplicate(true)
	if not biomes: biomes = Generator.partition_defaults(key,count)
	var types = []
	var attributes = []
	for i in count:
		var name = previous.regions[i+1].name if previous and previous.partition_space else "区%03d" % (i+1)
		var id = biomes.sites[name]
		types.append(id)
		attributes.append(biomes.types[id].attributes)
	var reuse = previous and (not previous.partition_space.get("uses_tiles",false) or previous.frozen.biomes==biomes)
	var space = previous.partition_space if reuse else P.build(key,count,rules,types,attributes)
	if space.has("error"):
		m.shape_error = space.error
		return
	_install(m,space,biomes)
	var names = Types.Names.generate(m,overrides)
	if names: m.frozen.place_names = names


static func _install(m,space,biomes):
	m.partition_space = space
	m.district_ids = space.ids
	var locations = []
	var packed = space.ids.duplicate()
	var labels = space.get("scale_data",{}).get("labels",[])
	for id in range(1,space.near.size()):
		var name = labels[id-1] if id<=labels.size() else "区%03d" % id
		var pos = space.anchors[id-1]
		locations.append([name,pos])
		m.index[name] = id
		m._add_region(name,pos)
		for other in space.near[id]:
			if other>id: packed.append_array(PackedByteArray([id,other]))
	m.frozen = {"format":m.FORMAT,"key":m.key,"locations":locations,
		"pixels":Marshalls.raw_to_base64(packed.compress(FileAccess.COMPRESSION_DEFLATE)),
		"waters":m.Deep.VERSION,"substrate":P.VERSION,"tile_model":{"version":2},"generated":true,
		"biomes":JSON.parse_string(JSON.stringify(biomes))}
	if space.has("scale_data"): m.frozen.scale_data = JSON.parse_string(JSON.stringify(space.scale_data,"",false,true))
	_project(m,space)


# 地块决定水陆及初值。旧版模拟需要的像素通道从作品读数构造，不参与分区。
static func _project(m,space):
	var values = [null]
	var canvas = space.get("scale_data",{}).get("canvas",{})
	for t in m.index:
		var id = m.index[t]
		var d = Types.definition(m,t)
		var water = d.params.surface=="水域"
		m.land[t] = "水域" if water else Types.display_name(d)
		var fields = Generator.Groups.Distribution.environment(d)
		var level = fields["海拔"]-fields["水深"]
		var wet = fields["湿度"]
		var temp = fields["温度"]
		var env = {}
		for field in Generator.CONDITIONS: env[field] = 0
		env.merge(fields,true)
		env["山地"] = 100 if level>47 else 0
		var r = m.regions[id]
		r.area = int(canvas.quotas[id-1]) if canvas else space.areas[id]
		r.height_sum = maxf(0,level)*r.area*0.01
		r.mountain = r.area if level>47 else 0
		r.wet = wet*r.area*0.01
		r.temp = temp*r.area*0.01
		r.near = space.near[id].duplicate()
		m.near[t] = r.near.map(func(n): return m.regions[n].name)
		m.cells[t] = {"id":id,"area":r.area,"center":r.center,"near":m.near[t],"environment":env}
		if canvas:
			var zone = canvas.zones[int(canvas.members[id-1])]
			m.cells[t].merge({"zone_id":zone[0],"zone_name":zone[1]})
		if space.has("scale_data"):
			var scale = space.scale_data
			m.cells[t].merge({"group_id":scale.groups[id-1][0],"group_name":scale.groups[id-1][1],
				"world_area":float(r.area)*scale.area/P.SIZE,"area_unit":scale.unit})
		values.append(Vector3(level,wet,temp)*0.01)
		if not water: m.land_count+=r.area
	for pair in space.borders:
		var a = m.regions[pair/256]
		var b = m.regions[pair%256]
		if (m.land[a.name]=="水域")!=(m.land[b.name]=="水域"):
			for r in [a,b]:
				r.coast = true
				m.cells[r.name].environment["沿海"] = 100
	m.ids.resize(P.SIZE)
	m.elevation.resize(P.SIZE)
	m.heat.resize(P.SIZE)
	m.rain.resize(P.SIZE)
	m.shore.resize(P.SIZE)
	m.flow.resize(P.SIZE)
	m.fill_depth.resize(P.SIZE)
	m.downstream.resize(P.SIZE)
	m.downstream.fill(-1)
	for p in P.SIZE:
		var id = m.district_ids[p]
		if not id: continue
		var v:Vector3 = values[id]
		# 保留旧地表与道路算法的边界保护。完整分区（含边框）始终由 district_ids 表示。
		var inside = p>=P.W and p<P.SIZE-P.W and p%P.W!=0 and p%P.W!=P.W-1
		if v.x>0 and inside: m.ids[p] = id
		m.elevation[p] = v.x if inside or v.x<0 else 0.0
		m.rain[p] = v.y
		m.heat[p] = v.z
		m.shore[p] = maxf(0,-v.x*35)
	m._pack()


# 快照保存实际像素与无向边，恢复不依赖工坊公式、模板库或随机序列。
static func restore(m,data):
	if data.get("waters")!=m.Deep.VERSION or data.get("generated")!=true: return false
	var model = data.get("tile_model")
	if not model is Dictionary or model.size()!=1 or model.get("version")!=2: return false
	var rows = data.get("locations")
	if not rows is Array or rows.is_empty() or rows.size()>255: return false
	var payload = data.get("pixels")
	if not payload is String or not payload or payload.length()>P.SIZE*2: return false
	var packed = Marshalls.base64_to_raw(payload)
	if not packed: return false
	var bytes = packed.decompress_dynamic(P.SIZE+255*254,FileAccess.COMPRESSION_DEFLATE)
	if bytes.size()<P.SIZE or bytes.size()%2: return false
	var anchors = PackedInt32Array()
	var names = {}
	var links = [[]]
	if not data.get("scale_data",{}) is Dictionary: return false
	var labels = data.get("scale_data",{}).get("labels",[])
	if not labels is Array or labels.size()>rows.size(): return false
	for i in rows.size():
		var row = rows[i]
		var expected = labels[i] if i<labels.size() else "区%03d" % (i+1)
		if not Generator.Groups._text(expected,40) or names.has(expected): return false
		if not row is Array or row.size()!=2 or row[0]!=expected: return false
		if not Types.whole(row[1],0,P.SIZE-1): return false
		anchors.append(int(row[1]))
		names[row[0]] = true
		links.append([])
	var custom = data.get("scale_data") is Dictionary and data.scale_data.has("canvas")
	var space = P.measure(bytes.slice(0,P.SIZE),anchors,custom)
	if space.has("error"): return false
	if data.has("scale_data"):
		var scale = data.scale_data
		if not scale is Dictionary or not Generator.Groups._number(scale.get("area"),0.001,1e9) or not Generator.Groups._text(scale.get("unit"),12): return false
		if not scale.get("groups") is Array or scale.groups.size()!=rows.size(): return false
		for pair in scale.groups:
			if not pair is Array or pair.size()!=2 or not Generator.Groups._text(pair[0],32) or not Generator.Groups._text(pair[1],24): return false
		if custom and not _valid_canvas(scale.canvas,space): return false
		space.scale_data = scale.duplicate(true)
	var last = 0
	for p in range(P.SIZE,bytes.size(),2):
		var a = bytes[p]
		var b = bytes[p+1]
		if a<1 or a>=b or b>=links.size() or a*256+b<=last: return false
		if custom and data.scale_data.canvas.members[a-1]!=data.scale_data.canvas.members[b-1]: return false
		last = a*256+b
		links[a].append(b)
		links[b].append(a)
	space.near = links
	space.edges = (bytes.size()-P.SIZE)/2
	var biomes = data.get("biomes")
	if Types.biomes_problem(biomes,names) or not biomes.sites.has_all(names.keys()): return false
	if biomes.types.values().any(func(d):return not d.has("params")): return false
	m.key = data.key
	_install(m,space,biomes)
	if data.has("place_names"):
		if not Types.Names.valid_names(data.place_names,m.land): return false
		m.frozen.place_names = data.place_names.duplicate()
	return true


static func _valid_canvas(canvas,space):
	if not canvas is Dictionary or not canvas.get("separate") is bool or not canvas.get("zones") is Array: return false
	var n = space.anchors.size()
	if not canvas.zones or canvas.zones.size()>n: return false
	for key in ["members","quotas"]:
		if not canvas.get(key) is Array or canvas[key].size()!=n: return false
	var ids = {}
	for pair in canvas.zones:
		if not pair is Array or pair.size()!=2 or not Generator.Groups._text(pair[0],16) or not Generator.Groups._text(pair[1],24) or ids.has(pair[0]): return false
		ids[pair[0]] = true
	var total = 0
	var used = {}
	for i in n:
		if not Types.whole(canvas.members[i],0,canvas.zones.size()-1) or not Types.whole(canvas.quotas[i],1,P.SIZE): return false
		used[canvas.members[i]] = true
		total+=int(canvas.quotas[i])
	for pair in space.borders:
		if canvas.members[pair/256-1]!=canvas.members[pair%256-1]: return false
	return total==P.SIZE and used.size()==canvas.zones.size()
