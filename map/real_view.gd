extends RefCounted
## 仅持有显示数据，不改地图通道。图层或年度切换时只比较用到的属性。
const F = preload("potential.gd")
const GradientField = preload("surface_gradient.gd")
const Paths = preload("potential_paths.gd")
const TEXTURES = ["纯色","岩纹","细雪","草甸","地块贴图"]
const BAND = {"source":"","defs":{},"base":"487256","tint":"968678","texture":"岩纹",
	"low":65.,"high":100.,"mix":1.,"opacity":1.,"transition":"平滑","blend":"覆盖"}
var plan = {}
var program = {}
var lighting = true
var image_lighting = true
var field
var paths
var last = {}
var watch = ""
var last_watch = ""
var active = false
var overlays = []
var slots = []
var table
var image
var changed = false
var options = {}
var band_override = {}
var input_field
var previous_input
var dirty = false
const LAYER = {"name":"专题图层","mode":"follow","opacity":.75,"blend":"正常","enabled":true}
const BLENDS = ["正常","正片叠底","滤色"]

static func layer():
	var d = LAYER.duplicate()
	d.band = BAND.duplicate(true)
	d.recipe = F.DEFAULT.duplicate(true)
	d.recipe.steps = [F.step("base","main")]
	d.recipe.coat.enabled = false
	return d

static func gradient_layer():
	var d = layer()
	d.name = "地表渐变"
	d.mode = "gradient"
	d.gradient = GradientField.DEFAULT.duplicate(true)
	d.recipe.light = 0.
	d.band.merge({"base":"93aa46","tint":"104425","texture":"草甸","low":0.,"high":1.},true)
	return d

static func valid_layers(layers):
	if not layers is Array or layers.size()>4: return false
	for d in layers:
		var keys = LAYER.keys()+["band","recipe"]
		if d is Dictionary and d.get("mode")=="gradient":
			keys.append("gradient")
			if not GradientField.valid(d.get("gradient")): return false
			if not d.get("band") is Dictionary or d.band.get("source")!="": return false
		if not F.exact(d,keys): return false
		if not d.name is String or not d.name.strip_edges() or d.name.length()>24 or not d.enabled is bool: return false
		if d.mode not in ["follow","own","coords","gradient"] or d.blend not in BLENDS: return false
		if not F.number(d.opacity,"opacity",{"opacity":[0,1]}) or band_problem(d.band) or F.problem(d.recipe): return false
		if (d.mode=="own")!=(d.recipe.main!=""): return false
	return true

func set_layers(layers):
	if not valid_layers(layers): layers = []
	if layers==options.get("layers",[]): return
	options.layers = layers.duplicate(true)
	overlays.clear()
	for item in options.layers:
		var part = get_script().new()
		part.options = item
		part.band_override = item.band
		overlays.append(part)
	dirty = true
var tiles = {}

static func band_problem(b):
	if not F.exact(b,BAND.keys()) or not b.source is String or b.texture not in TEXTURES: return "区间材质无效"
	if not F.color(b.base) or not F.color(b.tint) or not F.number(b.low) or not F.number(b.high): return "材质色或范围无效"
	if b.blend not in ["覆盖","正片叠底"] or b.transition not in ["线性","平滑","硬边"]: return "材质混合方式无效"
	for k in ["mix","opacity"]:
		if not F.number(b[k],k,{k:[0,1]}): return "材质强度无效"
	return F.definitions(b.defs,[b.source] if b.source else [])

static func conflict(defs,extra):
	for key in extra:
		if defs.has(key) and not F.A.same(defs[key],extra[key]): return "绘图属性 UUID 冲突 · "+key
	return ""

static func check(plan_data):
	var cfg = plan_data.get("real_view",{})
	if plan_data.has("real_view"):
		var issue = F.problem(cfg)
		if issue: return issue
	var pack = plan_data.get("genesis",{})
	if not pack is Dictionary or not pack.get("defs",{}) is Dictionary: return "属性定义格式无效"
	var defs = cfg.get("defs",{}).duplicate()
	var sources = [pack.get("defs",{})]
	var views = [plan_data.get("view_layers",{})]
	var library = plan_data.get("local_views",{})
	if not library is Dictionary or not library.get("view",{}) is Dictionary: return "本世界的视图格式无效"
	views.append_array(library.get("view",{}).values())
	for view in views:
		if not view is Dictionary or not valid_layers(view.get("draws",[])): return "绘制图层格式无效"
		for layer_data in view.get("draws",[]):
			sources.append_array([layer_data.recipe.defs,layer_data.band.defs])
	if not plan_data.get("fixed_map",{}) is Dictionary or not plan_data.get("generator",{}) is Dictionary: return "地图格式无效"
	var fixed = plan_data.get("fixed_map",{}).get("biomes",{})
	if not fixed is Dictionary: return "地图地块格式无效"
	for table in [plan_data.get("world_tiles",{}),plan_data.get("generator",{}).get("types",{}),fixed.get("types",{})]:
		if not table is Dictionary: return "请检查地块库"
		for t in table.values():
			if not t is Dictionary or not t.get("drawing",{}) is Dictionary or not t.get("genesis",{}) is Dictionary: return "请检查地块"
			var drawing = t.get("drawing",{})
			if drawing and (not drawing.has("visual") or not preload("visual_material.gd").valid(drawing.visual)): return "地块地貌配方无效，请先转换作品"
			if drawing.has("band"):
				var issue = band_problem(drawing.band)
				if issue: return issue
				sources.append(drawing.band.defs)
			if t.has("genesis"): sources.append(t.genesis.get("defs",{}))
	for source in sources:
		if not source is Dictionary: return "属性定义格式无效"
		for key in source:
			if not F.A.valid(source[key]): return "属性定义无效"
		var issue = conflict(defs,source)
		if issue: return issue
		defs.merge(source)
	return ""

static func weight(b,v):
	if v==null or is_nan(v): return 0.
	if b.transition=="硬边" or b.low==b.high: return float(v>=b.low)
	if b.transition=="线性": return clampf((v-b.low)/float(b.high-b.low),0,1)
	return F.ratio(b.low,b.high,v)

func bind(cfg,pack):
	program = pack
	if not cfg is Dictionary or (cfg and (F.problem(cfg) or conflict(pack.get("defs",{}),cfg.defs))): cfg = {}
	if plan!=cfg:
		if not plan or not cfg or plan.merged({"lighting":cfg.lighting},true)!=cfg: last = {}
		plan = cfg.duplicate(true)

func reset(shader):
	plan = {}
	program = {}
	overlays.clear()
	options = {}
	watch = ""
	last_watch = ""
	input_field = null
	previous_input = null
	shader.set_shader_parameter("real_map",null)
	shader.set_shader_parameter("real_table",null)
	image = null
	table = null
	_clear(shader)

func _clear(shader):
	dirty = true
	last = {}
	field = null
	paths = null
	tiles = {}
	active = false
	slots.clear()
	shader.set_shader_parameter("real_count",0)
	shader.set_shader_parameter("real_limit",5)

func install(map,shader):
	_clear(shader)
	if not "frozen" in map: return
	var biomes = map.frozen.get("biomes",{})
	for tid in biomes.get("sites",{}):
		var tile = biomes.types[biomes.sites[tid]]
		if tile.get("drawing",{}).has("band"): tiles[tid] = tile.drawing.band

func _rows(map,frame,cfg):
	var rows = {}
	var sites = map.frozen.get("biomes",{}).get("sites",{})
	var canvas = map.frozen.get("scale_data",{}).get("canvas",{})
	for tid in map.index:
		var id = map.index[tid]
		var h = F.holder(program,frame,tid,sites.get(tid,""))
		var data = {}
		for key in cfg.defs: data[key] = F.sample(cfg.defs,h,key)
		var band = band_override if band_override else tiles.get(tid,{})
		var zone = 1+int(canvas.members[id-1]) if canvas else 1
		var row = {"zone":zone,"group":map.cells.get(tid,{}).get("group_id",""),"values":data,"band":band,"mix":0.}
		if band and band.source and (band.source!=cfg.main or not cfg.enabled):
			row.mix = weight(band,F.sample(band.defs,h,band.source)[1])
		rows[id] = row
	return rows

func present(chart,frame):
	lighting = plan.get("lighting",true)
	_prepare(chart,frame)
	var refresh = changed or dirty
	for part in overlays:
		var item = part.options
		if not item.enabled or not item.opacity: continue
		var cfg = item.recipe
		part.input_field = null
		if item.mode=="gradient" and item.gradient.fade: part.input_field = field
		if item.mode=="follow" and field and plan and plan.enabled and plan.main:
			cfg = cfg.duplicate(true)
			cfg.main = plan.main
			cfg.defs[plan.main] = plan.defs[plan.main]
			part.input_field = field
		part.lighting = lighting
		part.bind(cfg,program)
		if dirty: part.last = {}
		part._prepare(chart,frame)
		refresh = refresh or part.changed
	if not refresh: return
	_compose(chart)

func _compose(chart):
	var parts = [self] if active else []
	slots.clear()
	for part in overlays:
		var visible = part.options.enabled and part.options.opacity and part.active
		slots.append(parts.size() if visible else -1)
		if visible: parts.append(part)
	dirty = false
	chart.shader.set_shader_parameter("real_count",parts.size())
	if not parts: return
	var w = chart.world.W
	var h = chart.world.H
	var sheets = Image.create_empty(w,h*parts.size(),false,Image.FORMAT_RGBAF)
	var tables = Image.create_empty(256,3*parts.size(),false,Image.FORMAT_RGBAF)
	for i in parts.size():
		var part = parts[i]
		var cfg = part.plan if part.plan else F.DEFAULT
		stamp(part.table,cfg,part.options)
		sheets.blit_rect(part.image,Rect2i(0,0,w,h),Vector2i(0,h*i))
		tables.blit_rect(part.table,Rect2i(0,0,256,3),Vector2i(0,3*i))
	upload(chart.shader,tables,sheets,parts.size())

func _prepare(chart,frame):
	changed = false
	if options.get("mode")=="gradient":
		_gradient(chart)
		return
	var cfg = plan if plan else F.DEFAULT
	var enabled = cfg.enabled and cfg.main
	var coords = options.get("mode")=="coords"
	var unused = options.get("mode")=="follow" and not input_field and not band_override.get("source","")
	if unused or (not band_override and not tiles and not enabled):
		changed = active
		active = false
		last = {}
		field = null
		paths = null
		return
	var map = chart.world
	var rows = _rows(map,frame,cfg)
	if rows==last and watch==last_watch and input_field==previous_input:
		if image_lighting!=lighting:
			image_lighting = lighting
			image = _image(map.W,map.H,rows,cfg)
			changed = true
		return
	image_lighting = lighting
	previous_input = input_field
	changed = true
	last = rows
	last_watch = watch
	field = F.new()
	field.build(map.W,chart.district_ids,rows,cfg,map.key,watch,input_field,coords)
	paths = Paths.new()
	paths.build(field,rows,cfg.line)
	table = palette(rows)
	image = _image(map.W,map.H,rows,cfg)
	active = true

# 来源不随历史帧变化。仅在换图、编辑图层或关联的主场变化时重算。
func _gradient(chart):
	if last and input_field==previous_input: return
	previous_input = input_field
	changed = true
	active = false
	var map = chart.world
	var g = options.gradient
	var biomes = map.frozen.get("biomes",{})
	var sites = biomes.get("sites",{})
	var sources = GradientField.sources(biomes,g)
	var canvas = map.frozen.get("scale_data",{}).get("canvas",{})
	last = {}
	for tid in map.index:
		var id = map.index[tid]
		var zone = 1+int(canvas.members[id-1]) if canvas else 1
		var land = map.land[tid]!="水域"
		var hit = land and sources.has(sites.get(tid,""))
		active = active or hit
		last[id] = {"zone":zone,"land":land,"hit":hit,"band":band_override}
	field = null
	if not active: return
	field = F.new()
	GradientField.build(field,map.W,chart.district_ids,last,g,map.key,input_field)
	table = palette(last)
	image = Image.create_empty(map.W,map.H,false,Image.FORMAT_RGBAF)
	var coverage:PackedFloat64Array = field.surface
	for p in coverage.size():
		if not field.domains[p]: continue
		image.set_pixel(p%map.W,p/map.W,Color(weight(band_override,coverage[p]),0.,coverage[p],2.*field.domains[p]))

static func palette(rows):
	var table = Image.create_empty(256,3,false,Image.FORMAT_RGBAF)
	for id in rows:
		var b = rows[id].band
		if not b: continue
		table.set_pixel(id,0,Color(Color(b.base),b.opacity))
		table.set_pixel(id,1,Color(Color(b.tint),b.mix))
		table.set_pixel(id,2,Color(TEXTURES.find(b.texture),float(b.blend=="正片叠底"),0))
	return table

static func stamp(palette,cfg,opts):
	palette.set_pixel(0,0,Color(cfg.coat.color))
	palette.set_pixel(0,1,Color(cfg.line.color))
	palette.set_pixel(0,2,Color(opts.get("opacity",1.),BLENDS.find(opts.get("blend","正常")),float(opts.get("mode")=="gradient")))

static func upload(shader,table,image,count):
	shader.set_shader_parameter("real_count",count)
	shader.set_shader_parameter("real_table",ImageTexture.create_from_image(table))
	shader.set_shader_parameter("real_map",ImageTexture.create_from_image(image))

func _image(w:int,h:int,rows,cfg,lines=1.):
	var image = Image.create_empty(w,h,false,Image.FORMAT_RGBAF)
	var values:PackedFloat64Array = field.surface
	var domains:PackedInt32Array = field.domains
	var ids:PackedInt32Array = field.ids
	var c = cfg.coat
	var continuous = {}
	for id in rows:
		var b = rows[id].band
		continuous[id] = b and (not b.source or (cfg.enabled and b.source==cfg.main))
	for p in ids.size():
		if not ids[p]: continue
		var row = rows[ids[p]]
		var v = values[p]
		var mix = weight(row.band,v) if continuous[ids[p]] else row.mix
		var light = 0.
		var snow = 0.
		var z = domains[p]
		if z and (lighting or c.enabled):
			var dx = (values[p+1] if p%w<w-1 and domains[p+1]==z else v)-(values[p-1] if p%w and domains[p-1]==z else v)
			var dy = (values[p+w] if p+w<ids.size() and domains[p+w]==z else v)-(values[p-w] if p>=w and domains[p-w]==z else v)
			if lighting: light = clampf((dx*.55+dy*.45)*cfg.light,-.62,.56)
			if c.enabled:
				var slope = .5*sqrt(dx*dx+dy*dy)
				snow = c.strength*F.ratio(c.low,c.high,v)*(1.-c.reduce*smoothstep(c.steep*.4,c.steep,slope))
		image.set_pixel(p%w,p/w,Color(mix,light,snow,2.*z+paths.ink[p]*lines))
	return image
