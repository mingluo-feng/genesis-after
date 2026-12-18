extends "res://map/metric_sources.gd"
## 指标映射只管色带、范围与叠放。数值的来源、单位和地区归属由 metric_sources 提供。
const LIMIT = 8
const CURVES = {"linear":"线性","sqrt":"平方根","highlight":"突出低值"}
const BLENDS = {"normal":"正常","multiply":"正片叠底","screen":"滤色"}


static func preset(key):
	var info = spec(key)
	var low = "fff0ca"
	var high = "125544"
	if key in ["rain","water","pool","depth","flooded"]: high = "075988"
	if key in ["people","road","fields"]: high = "912e22"
	match info[3]:
		Domain.NATION:
			low = "83ffe4"
			high = "173379"
		Domain.ENTITY:
			low = "ffb972"
			high = "a01948"
		Domain.FEATURE: high = "281338"
	var row = {"source":key,"low":low,"high":high,"start":0,"end":info[1],"opacity":100}
	if key=="pool": row.curve = "sqrt"
	return row


static func number(n):
	return str(int(n)) if n==floorf(n) else String.num(n,3)


static func valid(row):
	if not row is Dictionary or row.size()!=6+int(row.has("curve"))+int(row.has("blend"))+int(row.has("enabled")) or not known(row.get("source")): return false
	if not CURVES.has(row.get("curve","linear")): return false
	if not row.get("enabled",true) is bool or not BLENDS.has(row.get("blend","normal")): return false
	for k in ["low","high"]:
		var c = row.get(k)
		if not c is String or c.length()!=6 or not Color.html_is_valid(c): return false
	for k in ["start","end","opacity"]:
		var n = row.get(k)
		var custom = k!="opacity" and not SOURCES.has(row.source)
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or n!=floorf(n): return false
		if n<(-Features.LIMIT if custom else 0) or n>(Features.LIMIT if custom else 100000000): return false
	return row.start!=row.end and row.opacity<=100


static func legend(row,year,names={}):
	var info = spec(row.source,names)
	if row.source=="rain" and not year: return "年降雨 · 首年结算后显示"
	return "%s  %d → %d%s" % [info[0],row.start,row.end,info[2]]


static func palette(world,columns,rows):
	var image = Image.create_empty(256,1,false,Image.FORMAT_RGBA8)
	var any_data = false
	var sparse = {}
	for row in rows:
		if row.start==0 and spec(row.source)[3] in [Domain.ENTITY,Domain.FEATURE]:
			sparse[row.source] = true
	for t in world.index:
		var color = Color.TRANSPARENT
		for row in rows:
			if not row.opacity or not row.get("enabled",true): continue
			var n = columns[row.source].get(t)
			if n==null: continue
			var f = clampf((float(n)-row.start)/(row.end-row.start),0,1)
			match row.get("curve","linear"):
				"sqrt": f = sqrt(f)
				"highlight":
					if f>0: f = .32+.68*sqrt(f)
			var dye = Color(row.low).lerp(Color(row.high),f)
			dye.a = row.opacity*.01
			# 休眠的实体也有地区记录。零值留一层淡色，避免盖住正在活动的地区。
			if n==0 and row.start==0 and sparse.has(row.source): dye.a *= .12
			if color.a>0 and row.get("blend","normal")!="normal":
				var blended = color*dye if row.blend=="multiply" else Color.WHITE-(Color.WHITE-color)*(Color.WHITE-dye)
				blended.a = dye.a
				dye = dye.lerp(blended,color.a)
			color = color.blend(dye)
			any_data = true
		image.set_pixel(world.index[t],0,color)
	return image if any_data else null
