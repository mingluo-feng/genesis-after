extends RefCounted
## 地图专用的步骤定义。复用地块公式白名单，编辑时检查后续步骤需要的输入。
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const LIMIT = 40
const OPS = {
	"value":["写入临时量","A.编号","用步骤名称作为变量名。后续公式用 A.名称 读取，未命中的地块保留原值或取 0。"],
	"x":["设置横坐标","A.列 + 0.5","按地块计算横坐标。行列从 0 开始，编号从 1 开始。"],
	"y":["设置纵坐标","A.行 + 0.5","按地块计算纵坐标。使用格点单位后，添加「等比铺开」映射到地图。"],
	"spread":["分散布点","12","逐次选择距已有中心最远的候选点。公式决定每块候选点数，取 1～30。"],
	"fit":["等比铺开","","按中心范围整体缩放到 480 × 300，保持两轴比例。"],
	"size":["设置面积权重","A.面积权重 * 1.2","100 为基准，范围 1～1000。数值越大越容易占据空间，下次划界生效。"],
	"ratio":["设置长宽比","A.长宽比 * 1.2","100 为基准，范围 1～1000。数值越大越偏向横向延伸，下次划界生效。"],
	"cost":["计算移动代价","4 + A.噪声 * 0.18","噪声取 0～100。可叠加前一步代价，初始为 1。结果取 1～100，累计划界时使用。"],
	"nearest":["按距离划界","","按中心距离、面积权重和长宽比分配空间，写入面积、质心与共边。"],
	"path":["按累计代价划界","","从所有中心同时扩张，比较累计移动代价。未设置代价时每步为 1。"],
	"link":["建立相邻","A.共边","对所有地块对试算，结果大于 0 时建立双向连接。甲的编号小于乙。"],
	"unlink":["断开相邻","A.距离 - 40","对已有连接试算，结果大于 0 时断开。填 1 可清空全部连接。"]
}
const TARGET = {"x":"横坐标","y":"纵坐标","size":"面积权重","ratio":"长宽比"}
const TILE = ["编号","数量","行","列","奇数行","列数","行数","随机","面积权重","长宽比","邻数"]
const OBJECT_OPS = ["value","x","y","size","ratio"]
const PAIR_OPS = ["link","unlink"]
const REFS = ["横坐标","纵坐标","面积","质心横","质心纵"]
const BASE = {"spread":false,"path":false,"x":"A.列 + 0.5","y":"A.行 + 0.5",
	"cost":"4 + A.噪声 * 0.18","link":"A.共边","shapes":{},"overrides":{}}
# 每项依次为操作、稳定编号、可选公式和名称。预设展开后与用户编写的步骤完全相同。
const GRID_END = [["fit","fit"],["nearest","allocate"],["link","link"]]
const PRESETS = {
	"自然分区":[["spread","spread"],["cost","cost"],["path","allocate"],["link","link"]],
	"规则方格":[["x","x"],["y","y"]]+GRID_END,
	"规则六边形":[["x","x","A.列 + 0.5 + A.奇数行 * 0.5"],["y","y","(A.行 + 0.5) * 0.8660254"]]+GRID_END,
	"错落多边形":[["x","x","A.列 + 0.2 + A.随机 * 0.6"],["y","y","A.行 + 0.2 + A.随机 * 0.6"]]+GRID_END,
	"二次均衡":[["spread","spread"],["nearest","allocate"],
		["value","mean","480 * 300 / A.数量","平均面积"],
		["value","factor","min(2, 0.5 + 0.5 * A.平均面积 / A.面积)","调整系数"],
		["size","balance","A.面积权重 * A.调整系数"],
		["nearest","again"],["link","link"]]
}


static func make(op,id="",expr=""):
	return {"id":id if id else Crypto.new().generate_random_bytes(8).hex_encode(),"op":op,
		"name":"临时量" if op=="value" else OPS[op][0],"enabled":true,"when":"","expr":expr if expr else OPS[op][1]}


static func upgrade(r):
	if not r is Dictionary or r.has("steps"): return r
	if r.size()!=BASE.size() or not r.has_all(BASE.keys()) or not r.spread is bool or not r.path is bool: return {}
	for key in ["x","y","cost","link"]:
		if not r[key] is String or not r[key]: return {}
	var steps = []
	if r.spread:
		steps.append(make("spread","spread"))
	else:
		steps.append_array([make("x","x",r.x),make("y","y",r.y),make("fit","fit")])
	if r.path: steps.append(make("cost","cost",r.cost))
	steps.append(make("path" if r.path else "nearest","allocate"))
	steps.append(make("link","link",r.link))
	return {"steps":steps,"shapes":r.shapes,"overrides":r.overrides}


static func preset(title):
	var steps = []
	for spec in PRESETS[title]:
		var s = make(spec[0],spec[1],spec[2] if spec.size()>2 else "")
		if spec.size()>3: s.name = spec[3]
		steps.append(s)
	return {"steps":steps,"shapes":{},"overrides":{}}


static func inputs(op,available):
	if op=="cost": return ["噪声","代价"]
	if op=="spread": return ["数量"]
	if op in PAIR_OPS:
		var names = ["甲","乙","相邻","同类","随机"]
		if "横坐标" in available and "纵坐标" in available: names.append("距离")
		if "面积" in available: names.append("共边")
		for name in available:
			if name=="随机": continue
			names.append("甲_"+name)
			names.append("乙_"+name)
		return names
	return available.duplicate() if op in OBJECT_OPS else []


static func outputs(fields,s):
	if s.op=="value":
		if s.name not in fields: fields.append(s.name)
	elif s.op in TARGET:
		if TARGET[s.op] not in fields: fields.append(TARGET[s.op])
	elif s.op=="spread":
		for k in ["横坐标","纵坐标"]:
			if k not in fields: fields.append(k)
	elif s.op in ["nearest","path"] and "面积" not in fields:
		fields.append_array(["面积","质心横","质心纵"])


static func compile(data):
	var rules = upgrade(data)
	if not rules is Dictionary or rules.size()!=3 or not rules.has_all(["steps","shapes","overrides"]):
		return {"error":"地图生成方案不完整"}
	if not rules.shapes is Dictionary or rules.shapes.size()>64: return {"error":"地块形状设置无效"}
	for id in rules.shapes:
		var pair = rules.shapes[id]
		if not id is String or id.length()>96 or not pair is Array or pair.size()!=2: return {"error":"地块形状格式无效"}
		for n in pair:
			if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n<25 or n>400 or int(n)!=n:
				return {"error":"面积与长宽比应在 25%～400% 之间"}
	if not rules.overrides is Dictionary or rules.overrides.size()>4096: return {"error":"手动邻接设置无效"}
	for key in rules.overrides:
		if not key is String or key.length()>7 or not rules.overrides[key] is bool: return {"error":"邻接格式无效"}
		var i = int(key.get_slice("-",0))
		var j = int(key.get_slice("-",1))
		if i<1 or j<=i or j>240 or key!="%d-%d" % [i,j]: return {"error":"邻接编号无效"}
	if not rules.steps is Array or not rules.steps or rules.steps.size()>LIMIT:
		return {"error":"请保留 1～%d 个生成步骤" % LIMIT}
	var program = []
	var fields = TILE.duplicate()
	var ids = {}
	var allocated = false
	var dirty = false
	var uses_tiles = not rules.shapes.is_empty()
	var identifier = RegEx.create_from_string("^"+Formula.IDENT+"$")
	var passes = 0
	for i in rules.steps.size():
		var s = rules.steps[i]
		var label = "第 %d 步" % (i+1)
		if not s is Dictionary or s.size()!=6 or not s.has_all(["id","op","name","enabled","when","expr"]) or not OPS.has(s.op):
			return {"error":label+"的操作无效"}
		if not s.id is String or not s.id or s.id.length()>48 or ids.has(s.id): return {"error":label+"编号重复或无效"}
		ids[s.id] = true
		if not s.name is String or not s.name.strip_edges() or s.name.length()>20 or s.name.strip_escapes()!=s.name or not s.enabled is bool:
			return {"error":label+"请填写 1～20 字的名称"}
		if not s.expr is String or not s.when is String or s.expr.length()>240 or s.when.length()>240:
			return {"error":label+"公式过长或格式无效"}
		if not s.enabled: continue
		label+="「"+s.name+"」"
		if s.op=="value" and (s.name in TILE+REFS or s.name.begins_with("图_") or not identifier.search(s.name)):
			return {"error":label+"请使用独立变量名，以汉字、字母或下划线开头"}
		if s.op in ["fit","nearest","path"] and not ("横坐标" in fields and "纵坐标" in fields):
			return {"error":label+"需要先设置两个坐标或分散布点"}
		if s.op in ["x","y"] and s.when and TARGET[s.op] not in fields:
			return {"error":label+"首次设置坐标须覆盖全部地块"}
		var result = {"row":s,"label":label,"refs":[]}
		var names = inputs(s.op,fields)
		var refs = {}
		for key in names: refs["A."+key] = true
		for key in ["expr","when"]:
			if key=="when" and not s.when: continue
			if (key=="expr" and not OPS[s.op][1]) or (key=="when" and s.op not in OBJECT_OPS):
				if s[key]: return {"error":label+"不接受该公式"}
				continue
			for token in Formula.references().search_all(s[key]):
				var name = token.get_string()
				if (name.begins_with("A.图_") and s.op in OBJECT_OPS) or (
						s.op in PAIR_OPS and (name.begins_with("A.甲_图_") or name.begins_with("A.乙_图_"))):
					refs[name] = true
					uses_tiles = true
				if not refs.has(name): return {"error":label+"无法读取 "+name+"，请检查前序步骤"}
				if name=="A.同类": uses_tiles = true
				result.refs.append(name.substr(2))
			result[key] = Formula.compile(s[key],refs)
			if not result[key]: return {"error":label+("条件" if key=="when" else "公式")+"有误"}
		outputs(fields,s)
		if s.op in ["spread","fit","x","y","size","ratio","cost"]: dirty = true
		if s.op in ["nearest","path"]:
			passes+=1
			if passes>6: return {"error":label+"每个方案最多划界 6 次"}
			allocated = true
			dirty = false
		program.append(result)
	if not allocated or dirty: return {"error":"请在布点或调整形状后添加划界步骤"}
	return {"steps":program,"uses_tiles":uses_tiles}
