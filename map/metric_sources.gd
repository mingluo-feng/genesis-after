extends RefCounted
## 每个来源只读当前帧，输出「地区编号 → 数值」。缺失的地区不参与着色。
const Readings = preload("res://simulation/tiles/environment_readings.gd")
const Features = preload("res://simulation/tiles/surface_features.gd")
const Entities = preload("res://simulation/entities/base.gd")
enum Domain { TILE, NATION, ENTITY, FEATURE, SPECIES }
const GROUPS = ["地块","国家","实体","地表要素","种族"]
const DEMOGRAPHY = {"count":"人数","share":"人口占比","fitness":"适应度","incoming":"迁入人数"}
# 保存时只使用来源编号。
const SOURCES = {
	"cover":["植被",100,"%",Domain.TILE],"rain":["年降雨",1200," 毫米",Domain.TILE],
	"water":["土壤水",180," 毫米",Domain.TILE],"pool":["地表水",4000," 毫米",Domain.TILE],
	"soil":["地力",100,"",Domain.TILE],"people":["人口",600," 人",Domain.TILE],
	"road":["道路",4," 级",Domain.TILE],"fields":["田地",65,"%",Domain.TILE],
	"nation/pop":["全国人口",1500," 人",Domain.NATION],"nation/land":["领土规模",12," 区",Domain.NATION],
	"nation/food":["全国存粮",3000,"",Domain.NATION],"nation/ore":["全国存矿",500,"",Domain.NATION],
	"entity/strength":["实体活动强度",8,"",Domain.ENTITY],"entity/units":["遗留物数量",100," 份",Domain.ENTITY],
	"entity/energy":["孕育能量",10000," 点",Domain.ENTITY],"entity/wonders":["实体数量",4," 个",Domain.ENTITY],
	"feature_density":["地表要素最高密度",100,"%",Domain.FEATURE],
	"canopy":["林冠",100,"%",Domain.TILE],"grass_cover":["草被",100,"%",Domain.TILE],
	"timber":["可制物料",400," 份",Domain.TILE],"trees":["树量",1000000,"",Domain.TILE],
	"grass":["草量",1000000,"",Domain.TILE],
	"depth":["洼地水深",600," 毫米",Domain.TILE],"arable":["可耕比例",100,"%",Domain.TILE],
	"flooded":["淹没面积",100,"%",Domain.TILE]
}


static func known(key):
	if not key is String: return false
	if SOURCES.has(key): return true
	var parts = key.split("/")
	if parts.size() not in [2,3]: return false
	if parts[0]=="attr": return parts.size()==2 and preload("res://simulation/genesis/attributes.gd").valid_id(parts[1])
	if parts[0]=="species":
		return parts.size()==3 and parts[2] in DEMOGRAPHY and parts[1].length() in range(1,129) and parts[1]==parts[1].strip_escapes().strip_edges()
	if parts[0]=="feature":
		return Features._valid_id(parts[1]) and (parts.size()==2 or (parts[2].length()<=10 and Features._valid_id(parts[2])))
	if parts[0]=="wonder":
		return Entities.valid_name(parts[1]) and (parts.size()==2 or Entities.valid_name(parts[2]))
	return false


static func spec(key,names={}):
	if SOURCES.has(key): return SOURCES[key]
	var parts = key.split("/")
	var name = names.get(parts[0]+"/"+parts[1],parts[1])
	if parts[0]=="attr": return [name,100,"",Domain.TILE]
	if parts[0]=="species":
		var number = parts[2] in ["count","incoming"]
		return [names.get(key,name)+" · "+DEMOGRAPHY[parts[2]],600 if number else 100," 人" if number else "%",Domain.SPECIES]
	if parts[0]=="feature":
		if parts.size()==2: return [name+" · 密度",100,"%",Domain.FEATURE]
		return [name+" · "+parts[2],100,"",Domain.FEATURE]
	if parts.size()==2: return [name+" · 数量",4," 个",Domain.ENTITY]
	return [name+" · "+parts[2]+"合计",100,"",Domain.ENTITY]


static func catalog(chart):
	var names = chart.attribute_names.duplicate()
	for id in chart.species_names:
		for key in DEMOGRAPHY:
			names["species/"+id+"/"+key] = chart.species_names[id]
	for id in chart.wonder_layer.definitions:
		var d = chart.wonder_layer.definitions[id]
		var key = "wonder/"+id
		names[key] = d.name
		for attr in d["属性"]: names[key+"/"+attr] = d.name
	for plans in chart.paint.layers.values():
		for id in plans:
			var d = plans[id].data
			var key = "feature/"+id
			if d.has("layer"): names[key] = d.name
			for attr in d.attributes.keys()+d.derived.keys(): names[key+"/"+attr] = d.name
	return names


static func _tile(key,tile,surface,year):
	match key:
		"people":
			var count = 0
			for n in tile.people.values(): count += n
			return count
	return Readings.value(key,tile,surface,year)


# 汇总使用国家编号，只有绘图时再按当年辖区展开。
static func nation_values(frame,key):
	var result = {}
	var field = key.get_slice("/",1)
	for id in frame.nations:
		var c = frame.nations[id]
		if c.has("fell") or c.has("awaiting") or not c.has(field): continue
		result[id] = c.land.size() if field=="land" else c[field]
	return result


static func _countries(frame,key):
	var result = {}
	var values = nation_values(frame,key)
	for t in frame.owners:
		var id = frame.owners[t]
		if values.has(id): result[t] = values[id]
	return result


static func _entities(frame,key):
	var result = {}
	var parts = key.split("/")
	if key=="entity/wonders" or parts[0]=="wonder":
		for s in frame.get("wonders",{}).get("instances",{}).values():
			if parts[0]=="wonder" and s.entity!=parts[1]: continue
			var n = 1 if parts.size()==2 else s.values.get(parts[2])
			if n!=null: result[s.region] = result.get(s.region,0)+n
		return result
	# 已投影到实体国家的实体强度只计算一次。孕育能量从千分点换算成点。
	for row in frame.get("entity_countries",[]):
		for t in row.sites:
			var n = row.sites[t].get(parts[1])
			if n!=null: result[t] = result.get(t,0)+(n*.001 if parts[1]=="energy" else n)
	return result


# 无居民时人数为零，占比未定义。适应度只使用当年已评估的族群。
static func _species(frame,key,registry):
	var sid = key.get_slice("/",1)
	var field = key.get_slice("/",2)
	var tiles = frame.get("tiles",{})
	if registry!=null and not registry.has(sid): return {}
	var result = {}
	if field=="incoming" and not frame.get("annual",{}).has("transfers"): return result
	for t in tiles:
		var people = tiles[t].get("people")
		if people==null: continue
		var count = people.get(sid,0)
		match field:
			"count": result[t] = count
			"share":
				var n = people.values().reduce(func(a,b):return a+b,0)
				if n: result[t] = 100.0*count/n
			"fitness":
				var assessment = frame.get("habitat",{}).get("regions",{}).get(t,{}).get("groups",{}).get(sid,{})
				if assessment.has("stress"): result[t] = 100-assessment.stress
			"incoming": result[t] = 0
	if field=="incoming":
		for e in frame.annual.transfers:
			if e.kind=="migration" and e.species==sid and result.has(e.to): result[e.to]+=e.count
	return result


static func project(frame,rows,paint,registry=null):
	var columns = {}
	var samples = null
	for row in rows:
		var key = row.source
		if columns.has(key): continue
		var values = {}
		match spec(key)[3]:
			Domain.SPECIES: values = _species(frame,key,registry)
			Domain.NATION: values = _countries(frame,key)
			Domain.ENTITY: values = _entities(frame,key)
			Domain.FEATURE:
				if samples==null: samples = paint.feature_samples(frame)
				for t in samples:
					if samples[t].has(key): values[t] = samples[t][key]
			Domain.TILE:
				for t in frame.get("tiles",{}):
					var n
					if key.begins_with("attr/"):
						n = frame.get("genesis",{}).get("objects",{}).get("tile/"+t,{}).get("values",{}).get(key.trim_prefix("attr/"))
						if not (n is float or n is int): continue
					else: n = _tile(key,frame.tiles[t],frame.get("surface",{}).get(t),frame.get("round",0))
					if n!=null: values[t] = n
		columns[key] = values
	return columns
