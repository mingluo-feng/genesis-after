extends RefCounted
## 按编号索引作用。公式读取只作证据，不从两个相邻增减猜测转化。

const OWNER = "district/owner"
const PEOPLE = "district/people"
const Actions = preload("../core/action_templates.gd")
var writes = {}
var readers = {}
var definitions = {}
var industries = {}
var names = {}


func add(id,actor,stage,reads,changes,details={}):
	definitions[id] = {"actor":actor,"stage":stage,"reads":reads,"writes":changes,"details":details}
	for key in changes: writes.get_or_add(key,[]).append(id)
	for key in reads: readers.get_or_add(key,[]).append(id)


func _init(model,production,config={},plan={},genesis={},evolution={}):
	for id in model.stores: names[model.stores[id].name] = id
	for i in production.canonical:
		var row = production.rows[i]
		var outputs = []
		for id in production.outputs(i,names): outputs.append("store/"+id)
		var key = "industry/"+row.id
		add(key,"allocation","production",[OWNER,PEOPLE],outputs,{"share":[0,100],"work":row.work})
		industries[key] = i
	for key in config.get("recipes",{}):
		var recipe = config.recipes[key]
		var scope = OWNER if recipe.scope=="owner" else "right/"+recipe.scope
		add("recipe/"+key,"automatic","processing",[scope,PEOPLE,"store/"+recipe.input],["store/"+recipe.output],recipe)
	for id in model.templates:
		var a = model.templates[id]
		var changes = a.gains.keys().map(func(k):return "store/"+k)
		for op in Actions.sequence(a,id,config):
			changes.append(OWNER if op=="owner" else PEOPLE if op=="migrate" else op)
		add("action/"+id,"country" if a.priority and a.type!="explore" else "separate","action",
			a.conditions.map(func(r):return r.key),changes,{"mode":a.mode,"both":a.costs,"success":a.gains,
			"area":a.area,"conditions":a.conditions,"ap":a.ap,"party":a.party,"explored":a.explored})
	for id in model.code:
		var output = "store/"+id if model.stores.has(id) else "formula/"+id
		add("basis/"+id,"automatic","close",references(model.code[id]),[output],{"purpose":"未推定"})
	civil(plan)
	for binding in evolution.get("index",{}):
		for rule in evolution.index[binding]:
			var key = JSON.stringify([binding,rule.trait_id,rule.rule,rule.start])
			add("modifier/"+key,"automatic","production",references(rule.gate+rule.amount,false),
				["district/"+rule.port],rule)
	for id in genesis.get("rules",{}):
		var r = genesis.rules[id]
		var reads = {}
		var changes = {}
		for expr in [r.get("when"),r.get("select",{}).get("where")]: _expression(expr,reads)
		for action in r.actions+r.get("otherwise",[]):
			_expression(action.get("expr"),reads)
			if action.has("attr"): changes["genesis/"+action.attr] = true
			if action.has("port"): changes["district/"+action.port] = true
		add("genesis/"+id,"automatic",str(r.get("stage",1)),reads.keys(),changes.keys(),r)


func _expression(expr,refs):
	if not expr is Array or not expr: return
	match expr[0]:
		"read": refs["genesis/"+expr[1]] = true
		"fact": refs["district/"+expr[1]] = true
		"actual": refs["receipt/"+expr[1]+"/"+expr[2]] = true
		_:
			for part in expr: _expression(part,refs)


func references(code,national=true):
	var refs = []
	for token in code:
		if token is Array:
			var key = "store/"+names[token[1]] if national and token[0]=="A" and names.has(token[1]) else ".".join(token)
			if key not in refs: refs.append(key)
	return refs


func civil(plan):
	for phase in plan.get("stages",{}):
		for stage in plan.stages[phase]:
			for row in plan.stages[phase][stage]:
				add("civil/"+row.id,"automatic",phase+str(stage),references(row.gate+row.amount,false),
					["civil/"+row.target],{"via":row.via,"actor":row.actor,"op":row.op,"gate":row.gate,"amount":row.amount})


func opportunities(resource):
	var result = {"actions":[],"shares":[],"paths":{},"passive":[]}
	var key = "store/"+resource
	var sources = [key]
	for producer in writes.get(key,[]):
		var row = definitions[producer]
		if industries.has(producer): result.shares.append(industries[producer])
		if row.stage in ["production","processing"]:
			for link in row.reads:
				if link not in sources: sources.append(link)
		elif row.actor=="automatic": result.passive.append(producer)
	for source in sources:
		for id in writes.get(source,[]):
			if definitions[id].actor!="country": continue
			var action = id.trim_prefix("action/")
			if action not in result.actions: result.actions.append(action)
			result.paths.get_or_add(action,[]).append(source)
	result.actions.sort()
	return result


static func controls(w,c,player=false):
	var active = []
	var idle = []
	var policies = []
	if w.genesis:
		for id in w.genesis.pack.traits:
			var policy = w.genesis.pack.traits[id].get("auto_policy",{})
			if not policy: continue
			if id in w.genesis.objects.get("world",{}).get("traits",[]):
				active.append(id)
				if policy not in policies: policies.append(policy)
			else: idle.append(id)
	var civil_law = not w.foundation_plan.is_empty()
	var custom = w.basis.custom_actions
	var source = "世界模板" if custom else "国家规律" if civil_law else "常规外派"
	var industry = "世界权重" if w.basis.weighted else "国家规律" if civil_law else "产业比较"
	return {"action":"手操" if player else source,"industry":"手操" if player else industry,
		"site":"手操" if player else "国家选址" if civil_law else "世界与国家偏好",
		"base":w.world_setup.get("auto_policy",{}),"active":active,"idle":idle,
		"effective":w.Automatic.active(w),"conflict":policies.size()>1,
		"civil":civil_law,"directive":w.directive if w.Hand.mandate(w,c) else {}}
