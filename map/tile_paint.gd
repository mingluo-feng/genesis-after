extends RefCounted
## 地块绘图只读模板、环境和指定帧。高度写入渲染副本，模拟和回放始终使用原地理。
const CHANNELS = {"height":"高度／水深","tint":"颜色","opacity":"不透明度","glow":"发光"}
const FLUID_CHANNELS = {"basin":"低洼覆盖","stream":"沿河道绘制"}
const ANNUAL = {"年度·本地留水":"retained","年度·地表水":"pool","年度·土壤水":"water",
	"年度·地下水":"groundwater","年度·年降雨":"rain","年度·植被":"cover","年度·田地":"fields","年度·径流量":"runoff"}
const FLUID = {"basin":{"source":"年度·本地留水","min":0,"max":240},
	"stream":{"source":"底图·汇流","min":0,"max":100},
	"rim":"84c2b9","core":"185576","light":0,"width":100,"alpha":100,"style_color":true}
var fluid_table
var fluid_sites = {}
var runoff_field = ""
var last_fluids = {}
var fluid_frame
var fluid_state
var fluid_surface
var fluid_original = false
var wet_basins = false
const Visual = preload("visual_material.gd")
const DEFAULT = {"visual":{},"scale":48,"strength":85,"low":"22476b","high":"80efd5","mix":65,
	"threshold":80,"accent":"ffcb72","condition":"","sign":">="}
const SIGNS = ["<","<=","=",">=",">"]
const Features = preload("res://simulation/tiles/surface_features.gd")
var layers = {}
var feature_names = {}
var feature_table
var last_layers = {}
var sites = {}
var sources = {}
var pixels = {}
var profile = PackedFloat32Array()
var elevation = PackedFloat32Array()
var height_bytes = PackedByteArray()
var base_texture
var relief_texture
var palette
var last = {}
var showing = false


static func defaults():
	var d = DEFAULT.duplicate(true)
	for key in CHANNELS: d[key] = {"source":"","min":0,"max":100}
	return d


static func _integer(n,lo,hi):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and n>=lo and n<=hi and floorf(n)==n


static func problem(d,sources_list):
	if not d is Dictionary or d.size()!=DEFAULT.size()+CHANNELS.size()+int(d.has("upright"))+int(d.has("fluid"))+int(d.has("band")) or not d.has_all(DEFAULT.keys()) or not d.get("upright",false) is bool: return "绘图设置不完整"
	if not Visual.valid(d.visual): return "请检查地貌材质、噪声和分布场范围"
	if d.has("band"):
		var band_error = preload("real_view.gd").band_problem(d.band)
		if band_error: return band_error
	for key in ["low","high","accent"]:
		if not d[key] is String or d[key].length()!=6 or not Color.html_is_valid(d[key]): return "请检查绘图颜色"
	if not _integer(d.scale,8,192) or not _integer(d.strength,0,100) or not _integer(d.mix,0,100): return "纹理尺寸或着色强度超出范围"
	if d.condition not in sources_list or d.sign not in SIGNS or not _integer(d.threshold,0,1000000): return "请检查绘图触发条件"
	var issue = _channels(d,CHANNELS,sources_list)
	if issue or not d.has("fluid"): return issue
	var f = d.fluid
	if not f is Dictionary or f.size()!=FLUID.size() or not f.has_all(FLUID.keys()) or not f.style_color is bool: return "流体效果设置不完整"
	for key in ["rim","core"]:
		if not f[key] is String or f[key].length()!=6 or not Color.html_is_valid(f[key]): return "请检查流体颜色"
	if not _integer(f.light,0,100) or not _integer(f.alpha,0,100) or not _integer(f.width,10,300): return "流体效果强度或宽度超出范围"
	return _channels(f,FLUID_CHANNELS,sources_list+ANNUAL.keys()+["底图·汇流"])


static func _channels(d,channels,allowed):
	for key in channels:
		var c = d.get(key)
		if not c is Dictionary or c.size()!=3 or not c.has_all(["source","min","max"]) or c.source not in allowed: return "请检查"+channels[key]+"的属性来源"
		if not _integer(c.min,0,1000000) or not _integer(c.max,0,1000000) or (c.source and c.min==c.max): return channels[key]+"的起点和终点须为不同的非负整数"
	return ""


static func _read(key,values,env):
	if key.begins_with("环境·"): return env.get(key.trim_prefix("环境·"),0)
	return values.get("图_"+key,0)


static func _value(channel,values,env,fallback):
	if not channel.source: return fallback
	var n = _read(channel.source,values,env)
	return clampf((n-channel.min)/float(channel.max-channel.min),0,1)


# 两种笔触只接收归一化读数。底图保留常年河槽，当年有径流记录时调节水面宽度。
static func _amount(c,values,env,annual):
	if not c.source: return 0.
	var n
	if c.source=="底图·汇流":
		n = 100. if not annual.has("runoff") else 62.+38.*smoothstep(0.,900.,annual.runoff)
	elif ANNUAL.has(c.source):
		n = annual.get(ANNUAL[c.source])
		if n==null or n<0: return 0.
	else:
		return _value(c,values,env,0.)
	return clampf((n-c.min)/float(c.max-c.min),0.,1.)


static func fluid_row(f,values,env,annual):
	return [Color(_amount(f.basin,values,env,annual),_amount(f.stream,values,env,annual)*f.width*.01,f.alpha*.01,f.light*.01),
		Color(Color(f.rim),float(f.style_color)),Color(f.core)]


static func fluid_image(rows):
	var image = Image.create_empty(256,3,false,Image.FORMAT_RGBAF)
	for id in rows:
		for i in 3: image.set_pixel(id,i,rows[id][i])
	return image


static func resolve(d,values,env):
	var height = _value(d.height,values,env,-1.)
	var opacity = _value(d.opacity,values,env,1.)*d.strength*.01
	var glow = _value(d.glow,values,env,0.)
	var color = Color(d.low).lerp(Color(d.high),_value(d.tint,values,env,0.))
	color.a = d.mix*.01 if d.tint.source else 0.
	if d.condition:
		var n = _read(d.condition,values,env)
		var k = d.threshold
		if [n<k,n<=k,is_equal_approx(n,k),n>=k,n>k][SIGNS.find(d.sign)]:
			color = Color(d.accent)
			color.a = d.mix*.01
	# 浮点贴图第二通道用负号标记正向平铺，旧作品仍按双向镜像采样。
	return [color,Color(height,-d.scale if d.get("upright",false) else d.scale,opacity,glow)]


# 视觉高程与视觉水深分别在海平面两侧变化。保留底图的沟脊，边缘向邻地过渡。
static func level(original,amount,shape,water):
	if amount<0: return original
	var v = clampf(.015+amount*shape*.86+(absf(original)-.2)*(.14+.32*amount),.006,1.)
	return -v if water else v


static func draw_layers(plans,values,env,year):
	return Features.read(plans,values,env,year)


static func layer_table(rows):
	var image = Image.create_empty(256,8,false,Image.FORMAT_RGBAF)
	for id in rows:
		for i in rows[id].size():
			image.set_pixel(id,2*i,rows[id][i][1])
			image.set_pixel(id,2*i+1,rows[id][i][0])
	return image


func install(map,ids,texture,shader):
	fluid_sites.clear()
	last_fluids.clear()
	fluid_frame = null
	fluid_state = null
	fluid_surface = null
	wet_basins = false
	runoff_field = ""
	var base_rows = {}
	var automatic = fluid_row(FLUID,{},{},{})
	for id in range(1,map.regions.size()): base_rows[id] = automatic
	fluid_table = ImageTexture.create_from_image(fluid_image(base_rows))
	shader.set_shader_parameter("fluid_table",fluid_table)
	shader.set_shader_parameter("has_basins",false)
	# 真实洼深只在换图时上传一次。绘图高度、切年和视图缩放均不重算流域。
	var depth = map.fill_depth.to_byte_array()
	if depth.size()==4*ids.size():
		var basins = Image.create_from_data(map.W,map.H,false,Image.FORMAT_RF,depth)
		shader.set_shader_parameter("basins",ImageTexture.create_from_image(basins))
	layers.clear()
	feature_names.clear()
	last_layers.clear()
	feature_table = null
	shader.set_shader_parameter("use_features",false)
	base_texture = texture
	relief_texture = null
	last.clear()
	pixels.clear()
	sites.clear()
	sources.clear()
	showing = false
	elevation.clear()
	profile.clear()
	height_bytes.clear()
	shader.set_shader_parameter("use_paint",false)
	shader.set_shader_parameter("original_ground",texture)
	if not "frozen" in map: return
	for t in map.index:
		var region = map.regions[map.index[t]]
		fluid_sites[t] = {"id":map.index[t],"area":maxi(1,region.get("area",1)),"plan":FLUID}
	var biomes = map.frozen.get("biomes",{})
	var raised = {}
	var compiled = {}
	for t in biomes.get("sites",{}):
		var d = biomes.types[biomes.sites[t]]
		if not d.has("drawing") and not d.get("features",[]): continue
		if d.get("features",[]):
			var template = biomes.sites[t]
			if not compiled.has(template):
				compiled[template] = Features.prepare(d.features,d.attributes.keys(),template).plans
			layers[t] = compiled[template]
			for f in d.features:
				if f.has("layer"): feature_names[f.id] = f.name
		var id = map.index[t]
		var initial_values = {}
		var fields = Features.initial(d)
		for key in fields: initial_values["图_"+key] = fields[key]
		sites[t] = {"initial":initial_values,"id":id,"drawing":d.get("drawing",{}),"env":Features.environment(map.cells.get(t,{}))}
		fluid_sites[t].plan = sites[t].drawing.get("fluid",FLUID)
		if d.has("drawing") and d.drawing.height.source and not map.shifts.has(t): raised[id] = PackedInt32Array()
	if not sites: return
	palette = ImageTexture.create_from_image(Image.create_empty(256,2,false,Image.FORMAT_RGBAF))
	shader.set_shader_parameter("tile_paint",palette)
	if raised: _prepare_relief(map,ids,raised)


func _prepare_relief(map,ids,raised):
	pixels = raised
	height_bytes = map.terrain_image.get_data()
	elevation = map.elevation.duplicate()
	profile.resize(ids.size())
	var w = map.W
	# 两遍距离变换仅在换图时计算。地区边界到内部的距离控制坡肩宽度。
	for p in ids.size():
		var id = ids[p]
		if not raised.has(id): continue
		raised[id].append(p)
		var x = p%w
		var edge = (x>0 and ids[p-1]!=id) or (p>=w and ids[p-w]!=id)
		profile[p] = 0 if edge else 1+minf(profile[p-1] if x else 6,profile[p-w] if p>=w else 6)
	for p in range(ids.size()-1,-1,-1):
		var id = ids[p]
		if not raised.has(id): continue
		if p%w<w-1: profile[p] = minf(profile[p],profile[p+1]+1 if ids[p+1]==id else 0)
		if p+w<ids.size(): profile[p] = minf(profile[p],profile[p+w]+1 if ids[p+w]==id else 0)
	for points in raised.values():
		for p in points: profile[p] = .42+.58*smoothstep(-.5,5.,profile[p])


func bind(pack):
	sources.clear()
	fluid_frame = null
	runoff_field = pack.get("outputs",{}).get("径流量","")
	for obj in pack.get("objects",[]):
		if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@"): continue
		var t = obj.scope.substr(1)
		if fluid_sites.has(t) and obj.get("start",true): sources[t] = obj


func feature_samples(frame):
	# 数值专题直接读取定义和当年存量，和纹样开关、显示强度无关。
	var samples = {}
	var state = frame.get("tile_laws",{}).get("state",{})
	for t in layers:
		var obj = sources.get(t,{})
		var values = state.get(obj.get("name",""),obj.get("values",sites[t].initial))
		var data = Features.read(layers[t],values,sites[t].env,frame.get("round",0))
		if data.error: continue
		var values_by_id = {}
		var i = 0
		for id in layers[t]:
			var d = layers[t][id].data
			var prefix = "feature/"+id
			if d.has("layer"):
				var density = data.layers[i][1].g*100.
				values_by_id[prefix] = density
				values_by_id["feature_density"] = maxf(values_by_id.get("feature_density",0.),density)
				i += 1
			for field in d.attributes.keys()+d.derived.keys():
				values_by_id[prefix+"/"+field] = data.fields[field]
		samples[t] = values_by_id
	return samples


func _fluids(chart,frame,state):
	if not fluid_sites: return
	var display = chart.display
	var coverage = display.alpha("pools")
	chart.shader.set_shader_parameter("pool_opacity",coverage)
	chart.strokes.rivers.material.set_shader_parameter("pool_opacity",coverage)
	var original = chart.ground.mode==1
	var surface = frame.get("surface")
	# 平移、点选、开关图层不重新求值。重新绑定模板或切换历史帧时才刷新色表。
	if (coverage or display.level("rivers")) and (not is_same(frame,fluid_frame) or original!=fluid_original or not is_same(surface,fluid_surface) or not is_same(frame.get("tile_laws"),fluid_state)):
		fluid_frame = frame
		fluid_surface = surface
		fluid_state = frame.get("tile_laws")
		fluid_original = original
		_update_fluids(state,{} if original or not surface else surface,not original and frame.get("round",0)>0)
	chart.shader.set_shader_parameter("has_basins",wet_basins and coverage>0.)
	chart.strokes.rivers.material.set_shader_parameter("has_basins",wet_basins and coverage>0.)


func _update_fluids(state,surface,annual_runoff):
	var rows = {}
	wet_basins = false
	for t in fluid_sites:
		var slot = fluid_sites[t]
		var site = sites.get(t,{})
		var obj = sources.get(t,{})
		var values = state.get(obj.get("name",""),obj.get("values",site.get("initial",{})))
		var annual = surface.get(t,{})
		if runoff_field and annual_runoff and values.has(runoff_field):
			annual = annual.merged({"runoff":values[runoff_field]/float(slot.area)})
		var row = fluid_row(slot.plan,values,site.get("env",{}),annual)
		wet_basins = wet_basins or row[0].r>0.
		rows[slot.id] = row
	if rows!=last_fluids:
		fluid_table.update(fluid_image(rows))
		last_fluids = rows


func present(chart,frame):
	var state = frame.get("tile_laws",{}).get("state",{}) if chart.ground.mode!=1 else {}
	_fluids(chart,frame,state)
	if not sites: return
	var display = chart.display
	var active = display.level("textures")>0
	var features = display.level("features")>0 and not layers.is_empty()
	chart.shader.set_shader_parameter("use_features",features)
	chart.shader.set_shader_parameter("feature_opacity",display.alpha("features"))
	if active!=showing:
		showing = active
		chart.shader.set_shader_parameter("use_paint",active)
		if pixels:
			chart.base.texture = relief_texture if active and relief_texture else base_texture
	if not active and not features: return
	var overlays = {}
	var colors = {}
	var changes = []
	for t in sites:
		var site = sites[t]
		var values = site.initial
		if sources.has(t):
			var obj = sources[t]
			values = state.get(obj.name,obj.values)
		if features and layers.has(t):
			var data = draw_layers(layers[t],values,site.env,frame.get("round",0) if state else 0)
			if not data.error:
				# 保留隐藏层的槽位，开关一层不会移动其他要素的纹样。
				var ids = data.painted
				for i in ids.size():
					data.layers[i][0].a = display.alpha(display.FEATURE+ids[i])
				overlays[site.id] = data.layers
		if not active or not site.drawing: continue
		var style = resolve(site.drawing,values,site.env)
		colors[site.id] = style
		if pixels.has(site.id) and (not last.has(site.id) or last[site.id][1].r!=style[1].r):
			changes.append(site.id)
	if features and overlays!=last_layers:
		last_layers = overlays
		var image = layer_table(overlays)
		if feature_table: feature_table.update(image)
		else: feature_table = ImageTexture.create_from_image(image)
		chart.shader.set_shader_parameter("feature_table",feature_table)
	if not active or colors==last: return
	last = colors
	var table = Image.create_empty(256,2,false,Image.FORMAT_RGBAF)
	for id in colors:
		table.set_pixel(id,0,colors[id][0])
		table.set_pixel(id,1,colors[id][1])
	palette.update(table)
	if not changes: return
	var map = chart.world
	for id in changes:
		var amount = colors[id][1].r
		for p in pixels[id]:
			elevation[p] = level(map.elevation[p],amount,profile[p],not map.ids[p])
			height_bytes[4*p] = clampi(128+roundi(elevation[p]*126),0,255)
	var image = Image.create_from_data(map.W,map.H,false,Image.FORMAT_RGBA8,height_bytes)
	if relief_texture: relief_texture.update(image)
	else: relief_texture = ImageTexture.create_from_image(image)
	chart.base.texture = relief_texture
