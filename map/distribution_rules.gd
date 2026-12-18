extends RefCounted
## 只描述分布请求，目标和作用对象都引用稳定编号。导入时仅在同名且唯一时重新绑定。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const PATTERNS = ["随机","均匀","聚集","带状","环状"]
const POSITIONS = ["中心","边缘","上方","下方","左侧","右侧","指定坐标","涂抹范围"]
const RELATIONS = ["靠近","远离","被包围","相互连接","避免相邻"]
const KINDS = ["自身分布","位置偏好","相邻规律","自定义公式"]
const MODES = [PATTERNS,POSITIONS,RELATIONS,["公式"]]
const COLS = 24
const ROWS = 16
const LIMIT = 64
const FIELDS = ["面积","横坐标","纵坐标","距中心","距边缘","邻区数","目标邻数","目标距离","随机"]


static func new_id():
	return Crypto.new().generate_random_bytes(8).hex_encode()


static func make(source,zone=""):
	return {"id":new_id(),"name":"聚集","enabled":true,"zone":zone,"sources":[source],"targets":[],
		"mode":"聚集","weight":80,"hard":false,"threshold":75,"centers":1,"spread":30,"angle":0,
		"x":50,"y":50,"paint":[],"filter":"","formula":"100 - A.距中心"}


static func kind(mode):
	for i in MODES.size():
		if mode in MODES[i]: return i
	return -1


static func choices(plan,types):
	var result = {}
	for row in plan.rows:
		result["g/"+row.id] = "分组 · "+row.name
		var tile = types.get(row.tile)
		if tile is Dictionary and tile.get("name") is String: result["t/"+row.tile] = "地块 · "+tile.name
	return result


static func zones(plan):
	var result = {"":"全部区域"}
	for z in plan.get("layout",{}).get("zones",[]): result[z.id] = z.name
	return result


static func matches(keys,row):
	return "g/"+row.id in keys or "t/"+row.tile in keys


static func environment(tile):
	var water = tile.get("params",{}).get("surface","")=="水域"
	var values = tile.attributes
	return {"海拔":0.0 if water else clampf(values.get("海拔",10),1,100),
		"水深":clampf(values.get("水深",20),1,100) if water else 0.0,
		"温度":clampf(values.get("温度",60),0,100),"湿度":clampf(values.get("湿度",50),0,100),
		"水面":100 if water else 0,"森林":tile.get("params",{}).get("植被",0)}


static func readings(tile):
	var a = environment(tile)
	for key in tile.get("params",{}):
		if typeof(tile.params[key]) in [TYPE_INT,TYPE_FLOAT]: a[key] = tile.params[key]
	a.merge(tile.attributes,true)
	return a


static func fields(plan,types):
	var names = {}
	for key in FIELDS: names["A."+key] = true
	var seen = {}
	for row in plan.rows:
		if not types.has(row.tile) or seen.has(row.tile): continue
		seen[row.tile] = true
		if not types[row.tile] is Dictionary or not types[row.tile].get("attributes") is Dictionary or not types[row.tile].get("params",{}) is Dictionary: continue
		var available = ["海拔","水深","温度","湿度","水面","森林"]
		for data in [types[row.tile].get("params",{}),types[row.tile].attributes]:
			for key in data:
				if key is String and typeof(data[key]) in [TYPE_INT,TYPE_FLOAT]: available.append(key)
		for key in available:
			names["A."+key] = true
			names["B."+key] = true
			names["A.邻均_"+key] = true
	names["B.面积"] = true
	return names


static func problem(plan,types):
	var rules = plan.get("distribution",[])
	if not rules is Array or rules.size()>LIMIT: return "分布规律最多 %d 条" % LIMIT
	if not rules: return ""
	var pool = choices(plan,types)
	var scopes = zones(plan)
	var seen = {}
	var names = fields(plan,types)
	for r in rules:
		if not r is Dictionary or not r.get("id") is String or r.id.length()!=16 or not r.id.is_valid_hex_number() or seen.has(r.id):
			return "分布规律编号无效或重复"
		seen[r.id] = true
		if not r.get("name") is String or not r.name.strip_edges() or r.name.length()>24 or r.name.strip_escapes()!=r.name: return "请填写规律名称"
		var title = "「"+r.name+"」"
		if not r.get("enabled") is bool or not r.get("hard") is bool or kind(r.get("mode"))<0: return title+"规律类型无效"
		if not scopes.has(r.get("zone")): return title+"请重新选择作用区域"
		for k in ["sources","targets"]:
			if not r.get(k) is Array or r[k].size()>pool.size(): return title+"对象列表无效"
			for id in r[k]:
				if not pool.has(id): return title+"请重新选择分组或地块"
		if not r.sources: return title+"请选择作用对象"
		if r.mode in RELATIONS and r.mode!="相互连接" and not r.targets: return title+"请选择目标"
		for k in ["weight","threshold","x","y","spread","angle","centers"]:
			var hi = 360 if k=="angle" else (24 if k=="centers" else 100)
			if not Types.whole(r.get(k),1 if k in ["weight","threshold"] else 0,hi): return title+"参数超出范围"
		if not r.get("paint") is Array or r.paint.size()>COLS*ROWS: return title+"范围无效"
		for p in r.paint:
			if not Types.whole(p,0,COLS*ROWS-1): return title+"范围坐标无效"
		if r.mode=="涂抹范围" and not r.paint: return title+"请在预览上涂抹范围"
		if not r.get("filter") is String or not r.get("formula") is String: return title+"缺少公式"
		if r.filter:
			if not r.targets: return title+"设置目标条件前需选择目标"
			var allowed = {}
			for field in names:
				if field.begins_with("B."): allowed[field] = true
			if not Formula.compile(r.filter,allowed): return title+"目标条件需使用 B.属性 的数值表达式"
		if r.mode=="公式" and not Formula.compile(r.formula,names): return title+"请检查公式和属性名"
		if r.mode=="公式" and ("B." in r.formula or "A.目标" in r.formula) and not r.targets: return title+"引用目标变量时需选择目标"
	return ""


static func portable(r,plan,types):
	var pool = choices(plan,types)
	var names = {}
	for ref in r.sources+r.targets: names[ref] = pool.get(ref,"")
	return {"version":1,"rule":r.duplicate(true),"names":names,"scope":zones(plan).get(r.zone,"")}


static func import_rule(data,plan,types):
	if not data is Dictionary or data.get("version")!=1 or not data.get("rule") is Dictionary or not data.get("names") is Dictionary:
		return {"error":"分布规律文件无效"}
	var r = data.rule.duplicate(true)
	var pool = choices(plan,types)
	var scopes = zones(plan)
	for k in ["sources","targets"]:
		if not r.get(k) is Array: return {"error":"缺少作用对象"}
		for i in r[k].size():
			var ref = r[k][i]
			if not ref is String: return {"error":"对象编号无效"}
			if pool.has(ref): continue
			var name = data.names.get(ref)
			if not name is String or pool.values().count(name)!=1: return {"error":"找不到唯一对应的分组或地块"}
			r[k][i] = pool.find_key(name)
	if not scopes.has(r.get("zone")):
		if not data.get("scope") is String or scopes.values().count(data.scope)!=1: return {"error":"请先建立对应区域"}
		r.zone = scopes.find_key(data.scope)
	r.id = new_id()
	var trial = plan.duplicate()
	trial.distribution = plan.get("distribution",[])+[r]
	var issue = problem(trial,types)
	return {"error":issue} if issue else {"rule":r}
