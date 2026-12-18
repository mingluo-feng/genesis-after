extends VBoxContainer
## 编辑模板的视觉映射。样地使用独立试算和正式地图的同一套着色器。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Paint = Types.Paint
const UI = preload("res://game/ui/observer_style.gd")
const SIZE = Vector2i(100,44)
var studio
var picks = {}
var limits = {}
var colors = {}
var numbers = {}
var sign
var previews = []
var debounce = Timer.new()
var previous_count = 0
var original = ""
var atlas
var upright = CheckBox.new()
var ordinary
var fluid
const Controls = preload("res://game/editors/map/drawing_controls.gd")
var controls = Controls.new()
var band_page
var band_tab
var band_data = {}
var band_on
var fluid_tab
var basic_tab
var follow_style = CheckBox.new()
var sample_basins
var terrain = preload("material_editor.gd").new()
var terrain_tab
var years


func build(owner_editor):
	studio = owner_editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	add_child(debounce)
	debounce.one_shot = true
	debounce.wait_time = .12
	debounce.timeout.connect(refresh)
	var tabs = studio.host._box(self,false,false,10)
	terrain_tab = UI.action(tabs,"地貌",_show_terrain,106,16)
	basic_tab = UI.action(tabs,"基础绘图",_show_fluid.bind(false),128,16)
	fluid_tab = UI.action(tabs,"流体效果",_show_fluid.bind(true),128,16)
	band_tab = UI.action(tabs,"区间材质",_show_band,128,16)
	band_page = studio.host._box(self,true,false,10)
	controls.update = studio._changed
	tabs.add_spacer(false)
	UI.action(tabs,"重置绘图",_reset,104,16)
	ordinary = studio.host._box(self,true,false,8)
	fluid = studio.host._box(self,true,false,8)
	var row = studio.host._box(ordinary,false,false,14)
	_label(row,"纹理周期")
	numbers.scale = studio._number(row,48,8,192)
	_label(row,"格")
	row.add_child(upright)
	upright.text = "正向平铺"
	upright.toggled.connect(studio._changed)
	row.add_spacer(false)
	_label(row,"纹理不透明度 %")
	numbers.strength = studio._number(row,85,0,100)
	_label(row,"着色强度 %")
	numbers.mix = studio._number(row,65,0,100)
	UI.rule(ordinary)
	for key in Paint.CHANNELS:
		row = _line(key,Paint.CHANNELS[key])
		_label(row,"从")
		var low = studio._number(row,0)
		_label(row,"到")
		var high = studio._number(row,100)
		limits[key] = [low,high]
		match key:
			"height": _label(row,"低 → 高　水域由浅到深")
			"opacity": _label(row,"透明 → 设定的不透明度")
			"glow": _label(row,"无 → 最亮")
			"tint":
				_color(row,"low")
				_label(row,"→")
				_color(row,"high")
	row = _line("condition","条件覆色")
	sign = studio._choice(row,Paint.SIGNS,">=",70)
	numbers.threshold = studio._number(row,80)
	_label(row,"时切换为")
	_color(row,"accent")
	_label(ordinary,"数值超过两端时保持端点效果。调换起止值可反向映射。视觉高度不改变海岸、河道和通行。")
	_build_fluid()
	add_child(terrain)
	terrain.build(studio)
	years = studio.host._box(self,true,true,8)
	UI.rule(years)
	row = studio.host._box(years,false,true,14)
	for year in [0,1,10]:
		var card = studio.host._box(row,true,true,6)
		var image = TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.size_flags_vertical = SIZE_EXPAND_FILL
		image.custom_minimum_size.y = 76
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		card.add_child(image)
		var material = ShaderMaterial.new()
		material.shader = preload("res://map/paper.gdshader")
		image.material = material
		for key in ["use_biomes","use_paint"]: material.set_shader_parameter(key,true)
		var ids = Image.create_empty(1,1,false,Image.FORMAT_R8)
		ids.fill(Color(1./255.,0,0))
		var tex = ImageTexture.create_from_image(ids)
		for key in ["region_ids","biome_ids"]: material.set_shader_parameter(key,tex)
		var caption = _label(card,"初始" if not year else "第 %d 年" % year)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		previews.append({"image":image,"year":year,"caption":caption})

	_show_terrain()

func _build_fluid():
	_label(fluid,"选择属性，设置从无到满的数值范围。调换起止值可反向映射。")
	for key in Paint.FLUID_CHANNELS:
		var row = _line(key,Paint.FLUID_CHANNELS[key])
		_label(row,"从")
		var low = studio._number(row,0)
		_label(row,"到")
		var high = studio._number(row,100)
		limits[key] = [low,high]
		_label(row,"湿润 → 浅滩 → 深色水面" if key=="basin" else "沿已有河道逐渐变宽")
	var line = studio.host._box(fluid,false,false,12)
	_label(line,"浅色")
	_color(line,"rim")
	_label(line,"深色")
	_color(line,"core")
	line.add_child(follow_style)
	follow_style.text = "河道沿用地图配色"
	follow_style.toggled.connect(studio._changed)
	line = studio.host._box(fluid,false,false,12)
	for key in ["alpha","width","light"]:
		_label(line,{"alpha":"不透明度 %","width":"河宽 %","light":"发光 %"}[key])
		numbers[key] = studio._number(line,Paint.FLUID[key],10 if key=="width" else 0,300 if key=="width" else 100)
	UI.action(line,"恢复水系",_reset_fluid,104,16)
	_label(fluid,"样地使用示意洼地和河道。年度读数仅在对局中可用。地图图层中的「积水」「河流」分别控制显示。")
	var depths = Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RF)
	for y in SIZE.y:
		for x in SIZE.x:
			var distance = Vector2((x-36.)/26.,(y-16.)/12.).length()
			depths.set_pixel(x,y,Color(maxf(0.,.1*(1.-distance)+.01*sin(.4*x+.5*y)),0,0))
	sample_basins = ImageTexture.create_from_image(depths)


func _show_band():
	_show_fluid(false)
	ordinary.hide()
	band_page.show()
	studio._highlight(basic_tab,false)
	studio._highlight(band_tab,true)
	_load_band(band_data if band_data else Controls.R.BAND,band_on and band_on.button_pressed)
	refresh()

func _load_band(data,on):
	for child in band_page.get_children():
		band_page.remove_child(child)
		child.queue_free()
	band_data = data.duplicate(true)
	controls.defs = band_data.defs.duplicate(true)
	controls.defs.merge(studio.attached_pack.get("defs",{}))
	if studio.world_mode: controls.defs.merge(studio.menu.settings.genesis_pack.get("defs",{}))
	band_on = CheckBox.new()
	band_on.text = "启用区间材质"
	band_on.button_pressed = on
	band_on.toggled.connect(studio._changed)
	UI.check(band_on)
	band_page.add_child(band_on)
	controls.band(band_page,band_data)
	_label(band_page,"同一编号随势能逐点变化，其他属性按整块取值。样地从左到右展示过渡。")

func _show_terrain():
	terrain.show()
	years.hide()
	fluid.hide()
	ordinary.hide()
	band_page.hide()
	for tab in [basic_tab,fluid_tab,band_tab]: studio._highlight(tab,false)
	studio._highlight(terrain_tab,true)
	refresh()

func _show_fluid(on):
	terrain.hide()
	years.show()
	studio._highlight(terrain_tab,false)
	band_page.hide()
	studio._highlight(band_tab,false)
	fluid.visible = on
	ordinary.visible = not on
	studio._highlight(fluid_tab,on)
	studio._highlight(basic_tab,not on)
	if is_visible_in_tree() and previews: refresh()


func _reset_fluid():
	var d = draft()
	d.erase("fluid")
	load_settings(d,false)
	studio._changed()


func _label(row,text):
	return studio.menu._text(row,text,16,UI.DIM)


func _line(key,title):
	var row = studio.host._box(fluid if key in Paint.FLUID_CHANNELS else ordinary,false,false,12)
	studio.menu._text(row,title,17,UI.TEXT).custom_minimum_size.x = 102
	picks[key] = studio._picker(row,OptionButton.new(),190)
	picks[key].item_selected.connect(studio._changed)
	picks[key].item_selected.connect(_toggle)
	return row


func _color(row,key):
	var control = ColorPickerButton.new()
	control.edit_alpha = false
	control.custom_minimum_size = Vector2(78,32)
	control.color_changed.connect(studio._changed)
	colors[key] = control
	row.add_child(control)


func _reset():
	load_settings(Paint.defaults(),false)
	studio._changed()


func load_settings(d,new_tile=true):
	if new_tile: terrain.load_visual(d.visual)
	else:
		terrain.visual = d.visual.duplicate(true)
		terrain._rebuild()
	_load_band(d.get("band",Controls.R.BAND),d.has("band"))
	upright.set_pressed_no_signal(d.get("upright",false))
	var f = d.get("fluid",Paint.FLUID)
	follow_style.set_pressed_no_signal(f.style_color)
	var fields = studio._keys()
	var entries = [""]+fields+Types.conditions()
	for key in picks:
		var box = picks[key]
		box.clear()
		box.add_item("沿用底图" if key=="height" else "不启用")
		for field in fields: box.add_item(field if field else "待命名")
		for env in Types.conditions(): box.add_item(env)
		var options = entries
		var plan = d
		if key in Paint.FLUID_CHANNELS:
			plan = f
			var extra = ["底图·汇流"]+Paint.ANNUAL.keys()
			for item in extra: box.add_item(item)
			options = entries+extra
		var source = d.condition if key=="condition" else plan[key].source
		box.select(maxi(0,options.find(source)))
	for key in limits:
		var c = f[key] if key in Paint.FLUID_CHANNELS else d[key]
		limits[key][0].set_value_no_signal(c.min)
		limits[key][1].set_value_no_signal(c.max)
	for key in colors: colors[key].color = Color(f[key] if key in f else d[key])
	for key in numbers: numbers[key].set_value_no_signal(f[key] if key in f else d[key])
	sign.select(Paint.SIGNS.find(d.sign))
	previous_count = fields.size()
	_toggle()


func _toggle(_index=0):
	for key in limits:
		for spin in limits[key]: spin.editable = picks[key].selected>0
	sign.disabled = picks.condition.selected==0
	numbers.threshold.editable = not sign.disabled


func uses(index):
	return picks.values().any(func(box):return box.selected==index+1)


func rename_fields(removed=-1):
	# 编辑过程中名称可能暂时为空或重名，属性按行跟随，环境按名称跟随。
	var indices = {}
	for key in picks:
		var idx = picks[key].selected-1
		if idx>=0 and idx<previous_count:
			indices[key] = idx+1-int(removed>=0 and idx>removed)
	load_settings(draft(),false)
	for key in indices: picks[key].select(indices[key])
	_toggle()


func draft():
	var d = Paint.defaults()
	d.visual = terrain.visual.duplicate(true)
	if band_on and band_on.button_pressed: d.band = band_data.duplicate(true)
	var f = Paint.FLUID.duplicate(true)
	f.style_color = follow_style.button_pressed
	if upright.button_pressed: d.upright = true
	for key in numbers:
		var plan = f if key in f else d
		plan[key] = int(numbers[key].value)
	for key in colors:
		var plan = f if key in f else d
		plan[key] = colors[key].color.to_html(false)
	for key in limits:
		var plan = f if key in f else d
		plan[key] = {"source":picks[key].text if picks[key].selected>0 else "",
			"min":int(limits[key][0].value),"max":int(limits[key][1].value)}
	if f!=Paint.FLUID: d.fluid = f
	d.condition = picks.condition.text if picks.condition.selected>0 else ""
	d.sign = sign.text
	return d


func refresh():
	if not is_visible_in_tree() or not studio.trial_panel: return
	debounce.stop()
	studio.texture_bar.visible = not terrain.visible
	studio.trial_panel.visible = not terrain.visible
	if terrain.visible: terrain.preview()
	else: studio._test()


func preview(d,env,rows):
	if not visible: return
	if terrain.visible: terrain.preview()
	if original!=d.image:
		original = d.image
		var img = Types.Art.image(Types.ground_texture(d.image),"tile")
		img.convert(Image.FORMAT_RGBA8)
		img.resize(128,128,Image.INTERPOLATE_LANCZOS)
		var sheet = Image.create_empty(512,512,false,Image.FORMAT_RGBA8)
		sheet.blit_rect(img,Rect2i(0,0,128,128),Vector2i.ZERO)
		atlas = ImageTexture.create_from_image(sheet)
	var plan = d.get("drawing",Paint.defaults())
	var water = env["水面"]>=50
	var noise = FastNoiseLite.new()
	noise.seed = 65
	noise.frequency = .047
	for card in previews:
		var paint = Paint.resolve(plan,rows[card.year],env)
		var material = card.image.material
		material.set_shader_parameter("real_count",0)
		if plan.has("band") and not fluid.visible:
			var b = plan.band
			var table = Image.create_empty(256,3,false,Image.FORMAT_RGBAF)
			Controls.R.stamp(table,Controls.R.F.DEFAULT,{})
			table.set_pixel(1,0,Color(Color(b.base),b.opacity))
			table.set_pixel(1,1,Color(Color(b.tint),b.mix))
			table.set_pixel(1,2,Color(Controls.R.TEXTURES.find(b.texture),float(b.blend=="正片叠底"),0))
			var ramp = Image.create_empty(100,1,false,Image.FORMAT_RGBAF)
			for x in 100: ramp.set_pixel(x,0,Color(Controls.R.weight(b,lerpf(b.low,b.high,x/99.)),0,0,0))
			Controls.R.upload(material,table,ramp,1)
		material.set_shader_parameter("fluid_sample",fluid.visible)
		if fluid.visible:
			var f = plan.get("fluid",Paint.FLUID)
			var inks = Paint.fluid_row(f,rows[card.year],env,{})
			material.set_shader_parameter("fluid_table",ImageTexture.create_from_image(Paint.fluid_image({1:inks})))
			material.set_shader_parameter("basins",sample_basins)
			material.set_shader_parameter("sample_color",Color("227f8a"))
		material.set_shader_parameter("use_paint",d.has("drawing"))
		material.set_shader_parameter("use_features",not d.get("features",[]).is_empty())
		if d.get("features",[]):
			var plans = Types.Features.prepare(d.features,d.attributes.keys()).plans
			var data_layers = Paint.draw_layers(plans,rows[card.year],env.merged({"面积":100}),card.year)
			var table = Paint.layer_table({1:data_layers.layers})
			material.set_shader_parameter("feature_table",ImageTexture.create_from_image(table))
		var info = Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
		info.fill(Color(1./255.,float(d.params.forest>0),float(water)))
		material.set_shader_parameter("biome_ids",ImageTexture.create_from_image(info))
		material.set_shader_parameter("biome_atlas",atlas)
		var palette = Image.create_empty(1,2,false,Image.FORMAT_RGBAF)
		for i in 2: palette.set_pixel(0,i,paint[i])
		material.set_shader_parameter("tile_paint",ImageTexture.create_from_image(palette))
		var data = Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
		for y in SIZE.y:
			for x in SIZE.x:
				var z = noise.get_noise_2d(x,y)
				var level = -env["水深"]*.01 if water else env["海拔"]*.01
				var h = Paint.level(level+.22*z,paint[1].r,.9+.2*z,water)
				data.set_pixel(x,y,Color((128.+126.*h)/255.,env["湿度"]*.01,env["温度"]*.01,.56 if water else 0.))
		card.image.texture = ImageTexture.create_from_image(data)
		material.set_shader_parameter("original_ground",card.image.texture)
		card.image.visible = true
