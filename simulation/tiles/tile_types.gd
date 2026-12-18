extends RefCounted
## 工坊模板、地图封存和法则之间的边界。属性初值属于地图，年度读数只取对应的历史帧。
const P = preload("res://simulation/tiles/laws/presets.gd")
const Features = preload("surface_features.gd")
const Impacts = preload("res://simulation/tiles/impacts.gd")
const Paint = preload("res://map/tile_paint.gd")
const Model = preload("res://simulation/tiles/laws/world.gd")
const Art = preload("res://game/ui/civilization_art.gd")
const Profile = preload("res://simulation/tiles/tile_profiles.gd")
const Names = preload("res://simulation/tiles/tile_names.gd")
const Files = preload("res://game/game_files.gd")
static var textures = {}
const Bases = preload("res://simulation/tiles/tile_bases.gd")
const TERRAIN_PRESETS = ["平原","森林","山地"]
const EXAMPLE = {"name":"魔力森林","attributes":{"魔力":600,"灵性":30},
	"rules":[{"enabled":true,"every":1,"when":"魔力","sign":"<","threshold":800,"target":"魔力","op":"增加","amount":10}]}
const SIGN = ["<","<=","=",">=",">"]
const PREFIX = "图_"
const ENV_PREFIX = "环境·"

const Readings = preload("environment_readings.gd")
const MARKER = "工坊地类"
const MAX_TYPES = 16
const MAX_FIELDS = 8
const MAX_RULES = 8


static func conditions():
	return P.ENVIRONMENT.map(func(key): return ENV_PREFIX+key)


static func identity(title):
	return "tile_"+title.sha256_text().left(24)


# 工坊可直接复制的示例。样式和规律随方案一起封存。
static func examples():
	var forest = EXAMPLE.duplicate(true)
	forest.id = identity(forest.name)
	forest.image = texture(true,Color("8344c2"))
	forest.params = Profile.blank()
	return [forest,tidal_example(),stone_example(),island_example()]


# 出厂作品顺序与 tools/tile_atlas.gd 的 4 × 2 图集一致，仅加载纹理时使用。
static func preset_texture(index):
	if not textures:
		var sheet = Image.load_from_file(Files.path("data/tile-atlas.png"))
		if not sheet or sheet.get_size()!=Vector2i(512,256): return ""
		var loaded = {}
		for i in 8:
			var img = sheet.get_region(Rect2i(i%4*128,i/4*128,128,128))
			loaded[i] = Marshalls.raw_to_base64(img.save_png_to_buffer())
		textures = loaded
	return textures[index]


# 旧图集的河谷和湿地含示意河道。只在地表平铺时换成同套草地，避免出现第二条河。
static func ground_texture(image):
	if image==preset_texture(3) or image==preset_texture(7): return preset_texture(5)
	return image


static func natural():
	var result = []
	for name in Profile.PRESETS:
		var title = name+"地块"
		var drawing = Paint.defaults()
		drawing.upright = true
		drawing.strength = 60
		drawing.visual = Paint.Visual.create(identity(title))
		var p = Profile.blank().merged(Profile.PRESETS[name],true).duplicate(true)
		result.append({"id":identity(title),"name":title,"params":p,"naming":{},
			"image":preset_texture(Profile.PRESETS.keys().find(name)),"attributes":{},"rules":[],"drawing":drawing})
	return result


static func display_name(d):
	var label = d.name.trim_suffix("地块")
	return d.name if label in ["","水域"] else label


# 旧作品只在进入新地图或编辑器时展开一次。快照回放不迁移。
static func independent(d):
	if d.has("params"): return d
	var copy = d.duplicate(true)
	var old = d.get("foundation",{})
	var id = old.get("id",Bases.TERRAIN.get(d.get("base",""),""))
	var p = Profile.blank()
	if id:
		p.merge(Profile.PRESETS[Bases.KINDS[id][0]].duplicate(true),true)
		p.merge(old.get("values",{}),true)
		if old.get("values",{}).has("植被"): p.cover_gain = 0
		if old.get("values",{}).has("food_capacity") or old.get("values",{}).has("habitat"): p.pressure = 0
	copy.erase("foundation")
	copy.erase("base")
	copy.params = p
	return copy


static func texture(forest,base):
	var img = Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
	img.fill(base)
	if forest:
		var rng = RandomNumberGenerator.new()
		rng.seed = 712
		# 环绕画布绘制树冠。边缘与相邻图块相接，缩小时仍能辨认亮面与林荫。
		img.fill(base.darkened(.64))
		for i in 132:
			var center = Vector2i(rng.randi_range(0,127),rng.randi_range(0,127))
			var radius = rng.randi_range(6,14)
			var crown = base.lerp(Color("211d44"),rng.randf_range(.0,.6))
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					var distance = Vector2(x,y).length()/radius
					if distance>rng.randf_range(.89,1.07): continue
					var light = clampf(.24-(x+y)*.025-distance*.2+rng.randf_range(-.08,.08),-.35,.55)
					var shade = crown.lightened(light) if light>0 else crown.darkened(-light)
					img.set_pixel(posmod(center.x+x,128),posmod(center.y+y,128),shade)
		for i in 15:
			var x = rng.randi_range(3,124)
			var y = rng.randi_range(3,124)
			img.fill_rect(Rect2i(x-2,y,5,1),Color("55dec9"))
			img.fill_rect(Rect2i(x,y-3,1,7),Color("78e7ef"))
			img.fill_rect(Rect2i(x-1,y-1,3,3),Color("d7fff9"))
	return Marshalls.raw_to_base64(img.save_png_to_buffer())


static func tidal_example():
	var title = "潮光藻"
	var img = Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	var noise = FastNoiseLite.new()
	noise.seed = 423
	noise.frequency = .16
	for y in 64:
		for x in 64:
			var bloom = noise.get_noise_2d(x,y)
			var algae = Color("0c3758").lerp(Color("127083"),smoothstep(-.42,.47,bloom))
			img.set_pixel(x,y,algae.lerp(Color("8ffff1"),smoothstep(.47,.72,bloom)))
	var drawing = Paint.defaults()
	drawing.tint = {"source":"荧光","min":20,"max":50}
	drawing.glow = drawing.tint.duplicate()
	drawing.low = "08456a"
	drawing.high = "36e2c0"
	drawing.mix = 35
	drawing.strength = 76
	drawing.scale = 92
	return {"id":identity(title),"name":title,"params":Profile.blank().merged({"surface":"水域"},true),"drawing":drawing,"image":Marshalls.raw_to_base64(img.save_png_to_buffer()),
		"attributes":{"荧光":20},"rules":[{"enabled":true,"every":1,"when":"环境·水面","sign":">=",
		"threshold":50,"target":"荧光","op":"增加","amount":3}]}


static func stone_example():
	var title = "生长石林"
	var drawing = Paint.defaults()
	drawing.height = {"source":"高度","min":0,"max":3000}
	drawing.tint = {"source":"晶体","min":0,"max":100}
	drawing.low = "356961"
	drawing.high = "efd6a2"
	drawing.strength = 65
	drawing.condition = "高度"
	drawing.threshold = 2500
	drawing.accent = "c3d9ea"
	var img = Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	var noise = FastNoiseLite.new()
	noise.seed = 61
	noise.frequency = .12
	for y in 64:
		for x in 64:
			var facet = absf(noise.get_noise_2d(x,y))
			img.set_pixel(x,y,Color("454956").lerp(Color("bbc7bc"),1.-facet))
	return {"id":identity(title),"name":title,"params":Profile.blank(),"drawing":drawing,"image":Marshalls.raw_to_base64(img.save_png_to_buffer()),
		"attributes":{"高度":300,"晶体":5},"rules":[
			{"enabled":true,"every":1,"when":"高度","sign":"<","threshold":3000,"target":"高度","op":"增加","amount":270},
			{"enabled":true,"every":1,"when":"晶体","sign":"<","threshold":100,"target":"晶体","op":"增加","amount":9}]}


static func island_example():
	var d = stone_example()
	d.name = "浮陆"
	d.id = identity(d.name)
	d.attributes = {"浮力":0}
	d.rules = [{"enabled":true,"every":1,"when":"","sign":"=","threshold":0,"target":"浮力","op":"增加","amount":10}]
	d.drawing = Paint.defaults()
	d.drawing.strength = 24
	d.drawing.tint = {"source":"浮力","min":0,"max":40}
	d.drawing.high = "d6c397"
	d.impacts = []
	for row in [["<=",30,"本地","抬升地表",260],["=",20,"本地","禁止通行",1],
			[">=",30,"共边邻地","增加降雨",90],[">=",70,"本地","降低地表",260]]:
		d.impacts.append({"enabled":true,"every":1,"when":"浮力","sign":row[0],"threshold":row[1],
			"target":row[2],"op":row[3],"amount":row[4]})
	return d


static func whole(n,lo=0,hi=1000000):
	return typeof(n) in [TYPE_FLOAT,TYPE_INT] and n>=lo and n<=hi and n==floorf(n)


static func problem(d):
	if not d is Dictionary or d.size()!=5+int(d.has("genesis"))+int(d.has("params"))+int(d.has("base"))+int(d.has("drawing"))+int(d.has("impacts"))+int(d.has("foundation"))+int(d.has("naming"))+int(d.has("features")) or not d.has_all(["id","name","image","attributes","rules"]): return "地块格式不完整"
	if d.has("genesis"):
		var issue = preload("res://simulation/genesis/package.gd").problem(d.genesis)
		if issue: return issue
		if d.genesis.objects or d.genesis.get("tile_types",{}).keys()!=[d.id]: return "地块持有者编号不匹配"
	if d.has("params"):
		if d.has("base") or d.has("foundation"): return "新版作品不能同时引用旧基底"
		var problem_text = Profile.problem(d.params)
		if problem_text: return problem_text
		var words = Names.defaults("").merged({"last":d.params.suffix},true)
		var issue = Names.problem(words,[])
		if issue: return "地名后缀 · "+issue
	if d.has("foundation"):
		var issue = Bases.problem(d.foundation)
		if issue: return issue
	if not d.name is String or not d.name or d.name.length()>12 or d.name!=d.name.strip_edges() or "\n" in d.name or "\r" in d.name or d.name=="水域" or (not d.has("base") and d.name=="保留原貌"): return "请取一个独立的地块名（1～12 字）"
	if d.id!=identity(d.name) or (d.has("base") and d.base not in TERRAIN_PRESETS): return "请检查地块编号和基础地形"
	if not Art.image(d.image,"tile"): return "地块图像无效"
	if not d.attributes is Dictionary or d.attributes.size()>MAX_FIELDS: return "最多 8 个属性"
	var identifier = RegEx.create_from_string("^"+Model.Formula.IDENT+"$")
	for key in d.attributes:
		if not key is String or key.length()>10 or not identifier.search(key): return "属性名限 1～10 字，可用汉字、字母、数字和下划线，首字不能是数字"
		if not whole(d.attributes[key]): return "属性初值应为 0～1000000 的整数"
	if d.has("features"):
		var compiled = Features.prepare(d.features,d.attributes.keys(),d.id)
		if compiled.error: return compiled.error
	if d.has("naming"):
		var issue = Names.problem(d.naming,d.attributes.keys()+conditions())
		if issue: return "地块命名 · "+issue
	if d.has("impacts"):
		var issue = Impacts.problem(d.impacts,d.attributes.keys()+conditions())
		if issue: return issue
	if d.has("drawing"):
		var issue = Paint.problem(d.drawing,[""]+d.attributes.keys()+conditions())
		if issue: return issue
		if d.drawing.has("band") and d.has("genesis"):
			issue = preload("res://map/real_view.gd").conflict(d.genesis.defs,d.drawing.band.defs)
			if issue: return issue
	return Features.annual_problem(d.rules,d.attributes)


# 同一作品在不同分布范围可以引用不同快照。版本键仅用于地图内部索引，不改作品名和稳定编号。
static func version_key(d):
	var canonical = JSON.stringify(JSON.parse_string(JSON.stringify(d)))
	return d.id+"@"+canonical.sha256_text()


static func biomes_problem(biomes,land={}):
	if not biomes is Dictionary or biomes.size()!=2 or not biomes.get("types") is Dictionary or not biomes.get("sites") is Dictionary: return "地图上的地块数据无效"
	if biomes.types.size()>MAX_TYPES+Profile.PRESETS.size() or biomes.sites.size()>255: return "地图地块种类或地区数量超限"
	for id in biomes.types:
		var d = biomes.types[id]
		var issue = problem(d)
		if issue: return issue
		if id not in biomes.sites.values() or (id!=d.id and id!=version_key(d)): return "地块定义和地区记录不一致"
	for t in biomes.sites:
		var id = biomes.sites[t]
		if not biomes.types.has(id) or (land and not land.has(t)): return "地块未对应当前地图的地区"
	return ""


static func definition(map,t):
	var biomes = map.frozen.get("biomes",{})
	return biomes.get("types",{}).get(biomes.get("sites",{}).get(t,""),{})


static func terrain(map,t):
	if map.independent(): return display_name(definition(map,t))
	return Bases.KINDS[Bases.kind(map,t)][0]


static func label(map,t):
	var title = terrain(map,t)
	var d = definition(map,t)
	return d.name if d else title


static func initial_fields(biomes,overrides):
	var fields = {}
	for t in biomes.get("sites",{}):
		var d = biomes.types[biomes.sites[t]]
		var values = Features.initial(d)
		for key in values:
			fields.get_or_add(key,{})[t] = values[key]
	for key in overrides:
		fields.get_or_add(key,{}).merge(overrides[key],true)
	return fields


static func bind_initial(pack,attributes):
	for key in attributes:
		var name = PREFIX+key
		var used = false
		for obj in pack.objects:
			if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@"): continue
			var t = obj.scope.substr(1)
			if attributes[key].has(t):
				obj.values[name] = attributes[key][t]
				used = true
		if used and not pack.fields.any(func(f):return f.name==name):
			pack.fields.append(P.field(name))


# 每种地块只编译一次，用类型标记匹配各实例。编辑器试算和正式局走同一执行器。
static func attach(pack,biomes):
	if not biomes: return ""
	if not biomes.types.values().any(func(d):return Features.annual(d) or d.get("impacts",[])): return ""
	if pack.fields.any(func(f):return f.name==MARKER): return "「工坊地类」是地块生成器的保留属性"
	var objects = {}
	for obj in pack.objects:
		if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@"): continue
		var t = obj.scope.substr(1)
		if not biomes.sites.has(t): continue
		if objects.has(t): return t+" 匹配了多个地块对象"
		if obj.get("start",true): objects[t]=obj
	if not objects.has_all(biomes.sites.keys()): return "当前法则缺少对应地区的地块对象，请换用原生地表"
	var ids = biomes.types.keys()
	ids.sort()
	pack.fields.append(P.field(MARKER))
	for t in biomes.sites:
		objects[t].values[MARKER] = ids.find(biomes.sites[t])+1
	for i in ids.size():
		var d = biomes.types[ids[i]]
		var annual = Features.annual(d)
		if not annual and not d.get("impacts",[]): continue
		for impact in d.get("impacts",[]):
			if not impact.has("field"): continue
			var attr = PREFIX+impact.field
			if attr in pack.outputs.values() or pack.fields.any(func(f):return f.name==attr and (f.mode!="存量" or f.has("input"))):
				return "世界作用只能增减普通自定义存量 · "+impact.field
		var group = "地块·"+d.name
		pack.groups.append(P.group(group))
		for j in annual.size():
			var r = annual[j]
			var checks = [P.condition("A."+MARKER,"=",str(i+1))]
			if r.when:
				var field = PREFIX+r.when
				if r.when.begins_with(ENV_PREFIX):
					var key = r.when.trim_prefix(ENV_PREFIX)
					field = _sample_field(pack,key)
					if not field: return "无法绑定环境读数 · "+key
				checks.append(P.condition("A."+field,r.sign,str(int(r.threshold))))
			var path = "A."+PREFIX+r.target
			var effect = P.effect(r.op,path if r.op=="减少" else "",path if r.op=="增加" else "",str(int(r.amount)))
			var rule = P.rule("%s·%d" % [d.name,j+1],"自身","全部","全部",checks,[effect],int(r.every),"年")
			rule.group = group
			rule.enabled = r.enabled
			pack.rules.append(rule)
	return ""


static func _sample_field(pack,key):
	for f in pack.fields:
		if f.get("input","")==key: return f.name
	var name = "基底_"+key
	if pack.fields.any(func(f):return f.name==name): return ""
	pack.fields.append(P.field(name).merged({"input":key}))
	return name


static func trial(d,years,environment={}):
	var p = P.empty()
	var values = {}
	var initial = Features.initial(d)
	for key in initial:
		p.fields.append(P.field(PREFIX+key))
		values[PREFIX+key] = initial[key]
	p.objects.append(P.object("样地","地块",values).merged({"scope":"@样地"}))
	for rule in Features.annual(d):
		if not rule.when.begins_with(ENV_PREFIX): continue
		var key = rule.when.trim_prefix(ENV_PREFIX)
		values[_sample_field(p,key)] = environment.get(key,0)
	var model = Model.new()
	var issue = attach(p,{"types":{d.id:d},"sites":{"样地":d.id}})
	if not issue: issue = model.prepare(p)
	if issue: return {"error":issue}
	var frame = model.start()
	var rows = [frame.state["样地"]]
	var compiled = Features.prepare(d.get("features",[]),d.attributes.keys())
	if compiled.error: return compiled
	var plans = compiled.plans
	var env = environment.merged({"面积":100})
	var opening = Features.read(plans,rows[0],env,0)
	if opening.error: return opening
	if opening.error: return opening
	var samples = [opening]
	var requests = []
	for i in years:
		frame = model.step(frame)
		if frame.error: return {"error":frame.error}
		var data = frame.state["样地"]
		if plans:
			var result = Features.advance(plans,data,env,i+1,"样地",Features.schedule(plans,i+1))
			if result.error: return result
			data.merge(result.updates,true)
			requests = result.requests
			samples.append(Features.read(plans,data,env,i+1))
		rows.append(data)
	return {"rows":rows,"features":samples,"requests":requests}


# 自主演化接口。调用者获得独立读数，申请交给未来的行为调度器，接口自身不结算。
static func inspect(world,frame,t,cached=null):
	var map = world.geography_at(frame,cached) if frame.has("terrain") else world.geography
	if not map: return {}
	if not map.land.has(t): return {}
	var d = definition(map,t)
	var sites = world.world_setup.regions.get("biomes",{})
	var source_id = sites.get("sites",{}).get(t,"")
	var origin = sites.get("types",{}).get(source_id,{})
	var current = Readings.inspect(frame,t,map)
	var facts = {"region":t,"surface":current.surface,"current":current,
		"source":{"id":source_id,"name":origin.get("name","")},
		"type":d.get("id",""),"name":label(map,t),"year":frame.round,"attributes":{}}
	if d.has("params"):
		facts.params = d.params.duplicate(true)
	else:
		facts.base = map.land[t]
		facts.foundation = d.get("foundation",{"id":Bases.kind(map,t),"values":{}}).duplicate(true)
		for key in facts.foundation.values: facts.foundation.values[key] = int(facts.foundation.values[key])
	if map.cells.has(t):
		var cell = map.cells[t]
		facts.id = cell.id
		facts.center = cell.center
		facts.area = cell.area
		facts.near = cell.near.duplicate()
		facts.environment = cell.environment.duplicate()
		if frame.has("terrain"):
			facts.routes = map.routes.get(t,map.near[t]).duplicate()
			facts.shift = map.shifts.get(t,0)
	var state = frame.get("tile_laws",{}).get("state",{})
	for obj in world.world_setup.get("tile_laws",{}).get("objects",[]):
		if obj.kind not in ["地块","水域"] or obj.get("scope","")!="@"+t: continue
		var data = state.get(obj.name,{})
		for key in obj.values:
			if key.begins_with(PREFIX) and data.has(key): facts.attributes[key.trim_prefix(PREFIX)] = data[key]
		if d.get("features",[]) and data:
			var plans = Features.prepare(d.features,d.attributes.keys(),d.id).plans
			var sample = Features.read(plans,data,Features.environment(map.cells[t]),frame.round)
			if not sample.error: facts.attributes.merge(sample.fields,true)
	return facts


static func request(facts,actor,field,delta):
	if not facts is Dictionary or not facts.has_all(["region","year","type","attributes"]) or not facts.attributes is Dictionary: return {}
	if typeof(delta) not in [TYPE_INT,TYPE_FLOAT] or not whole(absf(delta),1): return {}
	if not actor is String or not actor or not facts.attributes.has(field): return {}
	return {"actor":actor,"region":facts.region,"year":facts.year,"type":facts.type,"attribute":field,"delta":delta}
