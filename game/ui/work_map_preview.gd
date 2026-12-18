extends VBoxContainer
## 只还原作品的地理和地块。浏览时不切换世界设定，也不建立对局。
const Works = preload("res://game/world/works.gd")
const UI = preload("observer_style.gd")
var chart = preload("res://map/chart.gd").new()
var caption = Label.new()
var summary = ""
var worker = Thread.new()
var pending = {}
var running = {}


func _ready():
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",10)
	chart.setup_preview = true
	chart.framed_preview = true
	chart.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(chart)
	chart.pointed.connect(_describe)
	add_child(caption)
	caption.clip_text = true
	caption.add_theme_color_override("font_color",UI.DIM)
	caption.add_theme_font_size_override("font_size",17)
	hide()
	set_process(false)


func present(settings,kind,data,world=null,reference={}):
	var plan = data
	var label = ""
	if kind=="fill":
		if reference:
			plan = reference.duplicate(true)
			label = "所选母图"
		elif world and world.map_ready:
			plan = {"fixed_map":world.sample.space_copy(),
				"key":world.sample.key,"sea":world.sea.value,"hills":world.hills.value,"regions":world.sample.index.size()}
			if world.real_view: plan.real_view = world.real_view
			label = "当前母图"
		else:
			plan = settings._preset_plan(0)
			label = "示例母图"
		plan.generator = data
		label += "试铺"
	pending = {"settings":settings,"plan":plan.duplicate(true),"label":label,
		"boundaries":kind in ["space","partition_plan"]}
	running = {}
	chart.hide()
	caption.text = "正在绘制地图…"
	show()
	set_process(true)


func clear():
	pending = {}
	running = {}
	hide()


# 快速换选只绘制最后选中的作品，旧任务结束时丢弃它的结果。
func _process(_delta):
	if worker.is_started():
		if worker.is_alive(): return
		var result = worker.wait_to_finish()
		if running and is_visible_in_tree(): _display(result,running)
		running = {}
	if pending and is_visible_in_tree():
		running = pending
		pending = {}
		var plan = running.plan
		var settings = running.settings
		var spec = settings._spec(plan,plan.key)
		var build = _build.bind(settings,spec,plan)
		if worker.start(build)==OK: return
		_display(build.call(),running)
		running = {}
	pending = {}
	set_process(false)


func _exit_tree():
	if worker.is_started(): worker.wait_to_finish()


static func _build(settings,spec,plan):
	if plan.has("outline"):
		var space = Works.Outline.generate(plan.key,plan.outline,int(plan.regions))
		if space.has("error"): return space.error
		plan.fixed_map = space
		spec = settings._spec(plan,plan.key)
	var map = settings._build_data(spec,plan.get("terrain_edits",{}))
	if map.shape_error: return map.shape_error
	if not map.land: return "没有可绘制的地区，请检查地图参数。"
	if plan.get("relief",{}) and map.frozen.locations.size()!=int(plan.regions):
		return "陆地不足，无法划分指定的地区数。"
	if plan.get("generator",{}):
		var layout = Works.G.generate(map,plan.generator)
		if layout.has("error"): return layout.error
		map = map.with_distribution(layout,plan.get("attributes",{}))
		if map.shape_error: return map.shape_error
	return map


func _display(map,request):
	if map is String or not map:
		caption.text = "无法预览　"+str(map)
		return
	var plan = request.plan
	chart.name_recipe = plan.get("naming",{})
	chart.name_fields = plan.get("attributes",{})
	chart.show_districts = request.boundaries
	chart.show_landmarks = not request.boundaries and plan.get("view_layers",{}).get("landmarks",true)
	chart.install(map)
	chart.reality.bind(plan.get("real_view",{}),plan.get("genesis",plan.get("generator",{}).get("genesis",{})))
	chart.reality.set_layers(plan.get("view_layers",{}).get("draws",[]))
	chart.reality.present(chart,{})
	chart.drag = false
	if request.boundaries and map.partition_space:
		# 空白分区恢复时共用一种占位地块，以分区色代替它的水面纹理。
		var palette = Image.create_empty(256,1,false,Image.FORMAT_RGBA8)
		for id in map.index.values():
			palette.set_pixel(id,0,Color("336b77").lerp(Color("abdac4"),(id*43%97)/96.0))
		chart.show_tiles(palette)
	chart.show()
	var prefix = request.label+"　·　" if request.label else ""
	summary = prefix+"种子 %s　·　%d 个地区"%[map.key,map.index.size()]
	if request.boundaries: summary += "　·　仅预览分区"
	caption.text = summary+"　　滚轮缩放，拖动平移"


func _describe(id):
	if not chart.visible: return
	chart.hovered_district = id
	if not id:
		caption.text = summary+"　　滚轮缩放，拖动平移"
		return
	var map = chart.world
	var key = map.regions[id].name
	var place = map.place_name(key)
	if not chart.show_districts: place += "　·　"+map.Types.label(map,key)
	caption.text = place+"　　"+summary
