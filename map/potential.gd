extends RefCounted
## 只读场。坐标和采样范围由地图提供，0 号域表示没有可参与运算的主势能。
const A = preload("res://simulation/genesis/attributes.gd")
const OPS = {
	"main":["主势能",0,{}],"attribute":["属性",0,{"source":""}],
	"constant":["常量",0,{"value":1.}],
	"noise":["连续噪声",0,{"frequency":.008,"octaves":3}],
	"warp":["偏移采样",2,{"frequency":.008,"octaves":3,"dx":49.,"dy":37.}],
	"smooth":["邻域平滑",1,{"passes":2}],
	"abs":["绝对值",1,{}],"invert":["反转",1,{}],"square":["平方",1,{}],
	"scale":["缩放",1,{"factor":1.}],"limit":["限幅",1,{"low":0.,"high":1.}],
	"range":["渐变",1,{"low":0.,"high":1.}],"add":["相加",2,{}],
	"product":["相乘",2,{}],"max":["取大",2,{}],"min":["取小",2,{}]
}
const LIMITS = {"passes":[1,8],"frequency":[.0001,1.],"octaves":[1,6],"dx":[-500,500],"dy":[-500,500]}
const DEFAULT = {"defs":{},"main":"","enabled":true,"steps":[],"output":"base",
	"coat":{"enabled":true,"low":105.,"high":136.,"steep":7.,"reduce":.94,"color":"edf7ff","strength":1.},
	"line":{"mode":"off","group":"","count":60,"width":1.,"color":"57c8ed","smooth":2},
	"lighting":true,"light":.08}

static func step(id,op,inputs=[],args={}):
	return {"id":id,"op":op,"inputs":inputs,"args":OPS[op][2].merged(args,true),"enabled":true}

static func recipe(main="",strength=""):
	var d = DEFAULT.duplicate(true)
	d.main = main
	d.steps = [step("base","main"),step("plain","smooth",["base"]),
		step("east","noise",[],{"frequency":.007}),step("north","noise",[],{"frequency":.007}),
		step("fold","warp",["east","north"]),step("gap","abs",["fold"]),
		step("span","scale",["gap"],{"factor":3.4}),step("crest","invert",["span"]),
		step("clip","limit",["crest"]),step("ridge","square",["clip"]),
		step("power","attribute",[],{"source":strength}) if strength else step("power","constant",[],{"value":60.}),
		step("rise","product",["ridge","power"]),step("result","add",["plain","rise"])]
	d.output = "result"
	return d

static func holder(program,frame,tid,tile):
	var key = "tile/"+tid
	if frame.has("genesis") or frame.has("round"):
		return frame.get("genesis",{}).get("objects",{}).get(key,{})
	var local = program.get("objects",{}).get(key,{}).get("initial",{})
	var initial = program.get("tile_types",{}).get(tile,{}).get("initial",{})
	return {"values":initial.merged(local,true)}

static func sample(defs,h,key):
	if not key or not defs.has(key): return [false,null]
	var v = A.peek(defs,h,key)
	if not A.numeric(v): return [false,null]
	return [h.get("values",{}).has(key),v]

static func ratio(lo,hi,v):
	if v==null: return 0.
	if lo==hi: return float(v>=hi)
	return smoothstep(lo,hi,v) if lo<hi else 1.-smoothstep(hi,lo,v)

var w:int
var ids:PackedInt32Array
var domains = PackedInt32Array()
var surface = PackedFloat64Array()
var inspect = PackedFloat64Array()

func _blur(values:PackedFloat64Array,passes:int):
	for i in passes:
		var out = values.duplicate()
		for p in ids.size():
			var zone = domains[p]
			if not zone or is_nan(values[p]): continue
			var sum = 2.*values[p]
			var n = 2
			for q in [p-1,p+1,p-w,p+w]:
				if q<0 or q>=ids.size() or domains[q]!=zone or is_nan(values[q]) or absi(p%w-q%w)>1: continue
				n+=1
				sum+=values[q]
			out[p] = sum/n
		values = out
	return values

func build(width,pixels,rows,d,seed_key,watch="",prior=null,coords=false):
	w = width
	ids = pixels if pixels is PackedInt32Array else PackedInt32Array(Array(pixels))
	domains.resize(ids.size())
	domains.fill(0)
	surface.resize(ids.size())
	surface.fill(NAN)
	inspect = PackedFloat64Array()
	if not d.enabled or (not d.main and not coords): return
	var any = false
	for p in ids.size():
		if not rows.has(ids[p]): continue
		var row = rows[ids[p]]
		var v = [true,0.] if coords else row.values[d.main]
		if v[1]!=null: surface[p] = v[1]
		if v[0]:
			domains[p] = row.zone
			any = true
	if prior: surface = prior.surface.duplicate()
	if not any: return
	var cache = {}
	var uses = {d.output:1}
	for s in d.steps:
		for key in s.inputs: uses[key] = uses.get(key,0)+1
	for s in d.steps:
		var buf = _run(s,cache,rows,seed_key)
		if s.id==watch: inspect = buf
		if uses.has(s.id): cache[s.id] = buf
		for key in s.inputs:
			uses[key]-=1
			if not uses[key]: cache.erase(key)
	var output:PackedFloat64Array = cache[d.output]
	for p in ids.size():
		if domains[p] and is_finite(output[p]): surface[p] = output[p]

func _run(s,cache,rows,seed_key):
	var a:PackedFloat64Array = cache[s.inputs[0]] if s.inputs else surface
	var b:PackedFloat64Array = cache[s.inputs[1]] if s.inputs.size()>1 else surface
	var op:String = s.op
	var k = s.args
	if not s.enabled: return a if s.inputs else _zeros()
	if op=="main": return surface.duplicate()
	if op=="smooth": return _blur(a,k.passes)
	var result = _zeros()
	var noise = FastNoiseLite.new()
	if op in ["noise","warp"]:
		noise.seed = hash(str(seed_key)+"/"+s.id)
		noise.frequency = k.frequency
		noise.fractal_octaves = k.octaves
	var lookup = {}
	if op=="attribute":
		for id in rows:
			var n = rows[id].values[k.source][1]
			lookup[id] = n if n!=null else NAN
	for p in ids.size():
		if not domains[p]: continue
		var x = a[p]
		if (s.inputs and is_nan(x)) or (s.inputs.size()==2 and is_nan(b[p])):
			result[p] = (b[p] if is_nan(x) else x) if op=="add" else NAN
			continue
		match op:
			"attribute": result[p] = lookup[ids[p]]
			"constant": result[p] = k.value
			"noise": result[p] = noise.get_noise_2d(p%w,p/w)
			"warp": result[p] = noise.get_noise_2d(p%w+k.dx*x,p/w+k.dy*b[p])
			"abs": result[p] = absf(x)
			"invert": result[p] = 1.-x
			"square": result[p] = x*x
			"scale": result[p] = x*k.factor
			"limit": result[p] = clampf(x,k.low,k.high)
			"range": result[p] = ratio(k.low,k.high,x)
			"add": result[p] = x+b[p]
			"product": result[p] = x*b[p]
			"min": result[p] = minf(x,b[p])
			"max": result[p] = maxf(x,b[p])
		if is_inf(result[p]): result[p] = 0.
	return result

func _zeros():
	var buf = PackedFloat64Array()
	buf.resize(ids.size())
	return buf

static func refs(d):
	var ids = []
	if d.main: ids.append(d.main)
	for s in d.steps:
		if s.op=="attribute" and s.args.source not in ids: ids.append(s.args.source)
	return ids

static func exact(d,keys):
	return d is Dictionary and d.size()==keys.size() and d.has_all(keys)

static func number(n,key="",limits=LIMITS):
	var bounds = limits.get(key,[-1000000,1000000])
	if not A.numeric(n) or n<bounds[0] or n>bounds[1]: return false
	return key not in ["passes","octaves","count","smooth"] or n==floorf(n)

static func color(v):
	return v is String and v.length()==6 and Color.html_is_valid(v)

static func definitions(defs,keys):
	if not exact(defs,keys): return "绘图所需属性定义不完整"
	for id in keys:
		if not A.valid_id(id) or not A.valid(defs[id]) or defs[id].type not in A.NUMBER:
			return "绘图只能引用数值属性"
	return ""

static func problem(d):
	if not exact(d,DEFAULT.keys()) or not d.enabled is bool or not d.main is String: return "真实视图格式无效"
	if not d.steps is Array or not d.steps or d.steps.size()>32: return "请保留 1～32 步"
	var known = {}
	var cost = 0
	for s in d.steps:
		if not exact(s,["id","op","inputs","args","enabled"]) or not s.enabled is bool or not OPS.has(s.op): return "未知处理步骤"
		if not s.id is String or not s.id.is_valid_identifier() or s.id.length()>32 or known.has(s.id): return "步骤编号无效或重复"
		var spec = OPS[s.op]
		if not s.inputs is Array or s.inputs.size()!=spec[1] or not known.has_all(s.inputs): return s.id+" 只能引用之前的结果"
		if not exact(s.args,spec[2].keys()): return s.id+" 参数不完整"
		for key in s.args:
			if key=="source":
				if not A.valid_id(s.args[key]): return s.id+" 请选择属性"
			elif not number(s.args[key],key): return s.id+" 参数超出范围"
		if s.op=="limit" and s.args.low>s.args.high: return "限幅下限超过上限"
		cost+=s.args.get("passes",0)
		known[s.id] = true
	if cost>12 or not known.has(d.output): return "请检查输出步骤，平滑总轮数不能超过 12"
	if not d.lighting is bool or not number(d.light,"light",{"light":[0,1]}): return "光照超出范围"
	var c = d.coat
	if not exact(c,DEFAULT.coat.keys()) or not c.enabled is bool or not color(c.color): return "覆盖层格式无效"
	for k in ["low","high","steep","reduce","strength"]:
		if not number(c[k],k,{"steep":[.0001,1000000],"reduce":[0,1],"strength":[0,1]}): return "覆盖参数超出范围"
	var l = d.line
	if not exact(l,DEFAULT.line.keys()) or l.mode not in ["off","down","up","target"] or not color(l.color): return "路径格式无效"
	if not l.group is String or l.group.length()>128 or (l.mode=="target" and not l.group): return "请选择终点组"
	for k in ["count","width","smooth"]:
		if not number(l[k],k,{"count":[1,144000],"width":[.1,3],"smooth":[0,4]}): return "路径画笔超出范围"
	return definitions(d.defs,refs(d))
