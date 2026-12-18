extends RefCounted
## 独立年度适配。正式入口不引用这里。向现有年度内核只传普通参数，保留原结算审计。
const World = preload("res://simulation/core/world.gd")
const Lab = preload("res://simulation/evolution/district.gd")
const Lifecycle = preload("res://simulation/evolution/lifecycle.gd")
const FORMAT = "evolution-frame-1"


static func _fail(frame,stage,error,denials=[]):
	return {"ok":false,"stage":stage,"error":error,"events":[],"denials":denials,
		"frame":frame.duplicate(true) if frame is Dictionary else {}}


static func start(state,pack):
	if not state is Dictionary: return _fail({},"prepare","需要地区世界快照")
	var plan = Lab.prepare(state,pack)
	if not plan.ok: return _fail({},"prepare",plan.error)
	if not Lab.Rules.in_integer_range(state.year,1,Lab.Rules.LAST_TICK):
		return _fail({},"prepare","地区年度从 1 开始")
	return {"ok":true,"frame":{"format":FORMAT,"state":state.duplicate(true),
		"pack":pack.duplicate(true),"used":{}}}


static func _validate(frame):
	if not Lab.Rules._shape(frame,["format","state","pack","used"]) or frame.format != FORMAT \
			or not frame.state is Dictionary or not frame.used is Dictionary:
		return "缺少演化快照或版本不受支持"
	if not Lab.Rules.in_integer_range(frame.state.get("year"),1,Lab.Rules.LAST_TICK): return "年份无效"
	for id in frame.used:
		if not Lab.Rules._id(id) or not Lab.Rules.in_integer_range(frame.used[id],1,int(frame.state.year)-1):
			return "变更来源记录无效"
	var plan = Lab.prepare(frame.state,frame.pack)
	return "" if plan.ok else plan.error


# Godot 的 JSON 解析会把整数改为浮点。局内快照保留 Variant 的数值类型和字典顺序，
# 禁止序列化和恢复对象。只用于本地试验记录，外部规则包仍走纯 JSON。
static func store(frame):
	var issue = _validate(frame)
	if issue: return {"ok":false,"error":issue}
	var payload = Marshalls.variant_to_base64(frame,false)
	return {"ok":true,"text":JSON.stringify({"payload":payload,"checksum":payload.sha256_text()})}


static func restore(text):
	var record = JSON.parse_string(text)
	if not Lab.Rules._shape(record,["payload","checksum"]) or not record.payload is String \
			or record.payload.sha256_text() != record.checksum:
		return _fail({},"restore","试验记录不完整或内容已改变")
	var frame = Marshalls.base64_to_variant(record.payload,false)
	var issue = _validate(frame)
	if issue: return _fail({},"restore",issue)
	return {"ok":true,"frame":frame}


# 将单一阶段的独立修正放入新选项副本。可与原有产业、天气、实体等来源并存。
static func project(state,plan,options):
	if not options is Dictionary or not options.get("tiles",{}) is Dictionary \
			or not options.get("population",{}) is Dictionary or not options.get("growth",{}) is Dictionary:
		return {"ok":false,"error":"年度选项无效"}
	if state.get("experiment",{}).get("nutrition") == World.Population.Nutrition.VERSION:
		for tid in state.tiles:
			if not state.tiles[tid].get("granary") is bool:
				return {"ok":false,"error":"启用营养结算时须先提供当年谷仓状态 · " + tid}
	var merged = options.duplicate(true)
	var tiles = merged.get_or_add("tiles",{})
	var incoming = tiles.get_or_add("modifiers",{})
	if not incoming is Dictionary: return {"ok":false,"error":"外部修正须为字典"}
	for key in incoming:
		if str(key).begins_with("evolution/") or str(key).begins_with("growth/"):
			return {"ok":false,"error":"外部修正占用了系统来源 · " + str(key)}
	var batch = Lab.project(state,plan,true)
	if not batch.ok: return batch
	# 新增特性与已装配的成长技能不可借不同的来源前缀重复入账。
	var legacy = {}
	for kind in ["species","country"]:
		var table = state.species if kind == "species" else state.countries
		for id in table:
			var owner = table[id]
			var skills = owner.get("growth_skills",[owner.get("growth_skill",{})])
			if not skills is Array: return {"ok":false,"error":"原有技能列表无效"}
			for skill in skills:
				if skill is Dictionary and skill.has("id"): legacy[[kind,id,skill.id]] = true
	for key in plan.index:
		var host = key[1]
		for rule in plan.index[key]:
			if state.year >= rule.start and state.year <= rule.until and legacy.has([host[0],host[1],rule.trait_id]):
				return {"ok":false,"error":"该宿主的成长技能已结算同名编号 · "+rule.trait_id}
	incoming.merge(batch.modifiers)
	return {"ok":true,"options":merged,"requests":batch.requests,"estimates":batch.estimates}


static func _environment_problem(state,adaptation):
	if not adaptation is Dictionary: return "环境评估需要地区字典"
	for tid in adaptation:
		if not state.tiles.has(tid) or not adaptation[tid] is Dictionary or not adaptation[tid].get("groups") is Dictionary:
			return "未知地区或环境评估缺少族群"
		for sid in adaptation[tid].groups:
			var fit = adaptation[tid].groups[sid]
			if not state.species.has(sid) or not fit is Dictionary or not fit.get("settle",true) is bool \
					or not Lab.Rules.in_integer_range(fit.get("stress",0),0,100) \
					or not Lab.Rules.in_integer_range(fit.get("birth"),0,100) \
					or not Lab.Rules.in_integer_range(fit.get("mortality",0),0,1000):
				return "族群环境评估无效 · " + str(sid)
	return ""


# 输入是独立快照，输出候选下一帧。外部只在成功时采用 frame。无 UI、存盘或实体回调。
static func run(frame,options={},orders=[],adaptation={}):
	var issue = _validate(frame)
	if issue: return _fail(frame,"opening",issue)
	var state = frame.state
	issue = _environment_problem(state,adaptation)
	if issue: return _fail(frame,"environment",issue)
	var changed = Lifecycle.apply(frame.pack,frame.used,state.year,orders)
	if not changed.ok: return _fail(frame,"lifecycle",changed.error)
	var plan = Lab.prepare(state,changed.pack)
	if not plan.ok: return _fail(frame,"prepare",plan.error)
	var batch = project(state,plan,options)
	if not batch.ok: return _fail(frame,"project",batch.error)
	var denials = []
	var errors = []
	batch.options.get_or_add("population",{}).entry_filter = Lab.entry_filter(state,plan,denials,errors)
	var result = World.run(state.duplicate(true),batch.options,adaptation.duplicate(true))
	if errors: return _fail(frame,"admission",errors.front())
	if not result.ok: return _fail(frame,"admission" if denials else result.stage,result.error,denials)
	var evidence = {}
	for request in batch.requests:
		var tid = request.target[0]
		if evidence.has(tid): continue
		var econ = result.tiles[tid].economy
		evidence[tid] = {"settlement_id":econ.settlement_id,"need":econ.need,"harvest":econ.harvest,"consumed":econ.consumed}
	var next = {"format":FORMAT,"state":result.state,"pack":changed.pack,"used":changed.used}
	return {"ok":true,"frame":next,"year":result.year,"events":result.events,"world":result.world,
		"tiles":result.tiles,"countries":result.countries,"species":result.species,"mobility":result.mobility,
		"orders":changed.orders,"transitions":changed.events,"requests":batch.requests,"estimates":batch.estimates,
		"denials":denials,"evidence":evidence}


static func preview(frame,options={},orders=[],adaptation={}):
	var result = run(frame,options,orders,adaptation)
	result.erase("frame")
	result.erase("events")
	return result
