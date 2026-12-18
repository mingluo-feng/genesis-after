extends Sprite2D
## 地区图层只读地区编号和归一化强度。像素只用于着色，不参与实体存放或结算。
const Geo = preload("geography.gd")
var ids = PackedByteArray()
var index = {}
var marked_count = 0
var combined = {}


func _init():
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	material = ShaderMaterial.new()
	material.shader = preload("entity_layer.gdshader")
	hide()


func install(map):
	clear()
	ids = map.district_ids.duplicate()
	index = map.index.duplicate()


func clear():
	hide()
	combined = {}
	ids = PackedByteArray()
	index = {}
	texture = null
	marked_count = 0


func present(values,color,key,brush=""):
	material.set_shader_parameter("combined",false)
	material.set_shader_parameter("accent",color)
	material.set_shader_parameter("dust",key == "contact")
	material.set_shader_parameter("mineral",key == "density")
	material.set_shader_parameter("crystal",key == "density" and brush == "crystal")
	marked_count = 0
	var palette = PackedColorArray()
	palette.resize(256)
	palette.fill(Color.BLACK)
	for t in values:
		if not index.has(t) or values[t] <= 0: continue
		var intensity = clampf(values[t],0,1)
		palette[index[t]] = Color(1.0,intensity,0.0)
		marked_count += 1
	var image = Image.create(Geo.W,Geo.H,false,Image.FORMAT_RG8)
	image.fill(Color.BLACK)
	for i in ids.size():
		var tint = palette[ids[i]]
		if tint.r: image.set_pixel(i%Geo.W,i/Geo.W,tint)
	texture = ImageTexture.create_from_image(image)
	show()


# 同一张 RGBA 纹理合成全世界的实体。黑晶、其他遗留物、活动可在同一区域叠加。
func shared(map,rows):
	if ids.is_empty(): install(map)
	var values = {}
	for row in rows:
		var crystal = row.get("brush","") == "crystal"
		for t in row.sites:
			var s = row.sites[t]
			if not s.units and not s.strength: continue
			var v = values.get(t,Color(0,0,0,0))
			if s.units:
				var coverage = maxf(0.01,s.density/1000.0)
				if crystal:
					v.r = 1.0
					v.g = minf(1.0,v.g+coverage)
				else: v.b = minf(1.0,v.b+coverage)
			if s.strength: v.a = minf(1.0,v.a+s.strength*0.45)
			values[t] = v
	if texture and combined == values:
		show()
		return
	combined = values
	marked_count = values.size()
	material.set_shader_parameter("combined",true)
	var palette = PackedColorArray()
	palette.resize(256)
	palette.fill(Color(0,0,0,0))
	for t in values: palette[index[t]] = values[t]
	var image = Image.create(Geo.W,Geo.H,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0,0))
	for i in ids.size():
		var v = palette[ids[i]]
		if v.r or v.b or v.a: image.set_pixel(i%Geo.W,i/Geo.W,v)
	texture = ImageTexture.create_from_image(image)
	show()
