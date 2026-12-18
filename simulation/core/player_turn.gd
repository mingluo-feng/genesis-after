extends RefCounted
## 本国行动期。只保存输入，判定和结算始终交给世界。撤回时从接手点重放。
const MODES = {"rest":"休养生息，暂停探索与扩张"}
var vacated = {}
var prefix = 0
var locked = 0
var actions = []
var checkpoint
var command
var attempted = {}


static func title(w,id):
	if id=="rest" and w.basis.custom_actions: return "休养生息，暂停自动行动"
	if id in MODES: return MODES[id]
	return "成长优先投入"+w.basis.skills[id].name


static func mandate(w,c):
	var d = w.directive
	if c.id != w.player or not d or w.turn > d.until: return ""
	if d.population and c.pop >= d.population: return ""
	return "执行国策「%s」，有效至第 %d 年。" % [title(w,d.mode),d.until]


static func cost_problem(w,c,kind):
	var cost = w.rules.cost[kind]
	if c.moves < cost.ap: return "行动力不足"
	if c.pop <= cost.pop: return "需至少留守 1 人"
	if c.food < cost.get("food",0): return "存粮不足"
	return ""


# 若读档后换了本国，目标国之前可能已有手操过的席位。按原顺序逐个执行。
func begin(w,cid,count,earlier=[]):
	if cid not in w.order or w.nations[cid].pop <= 0 or not w._whole(count,0,1000000): return false
	if not earlier is Array: return false
	var prior = []
	vacated = {} if w.cfg.rules_version == w.LEGACY else w._withdrawals()
	for id in w.order:
		if id == cid: break
		if prior.size() < earlier.size():
			var row = earlier[prior.size()]
			if not valid(w,row) or not row[5]: return false
			if row[1] == id:
				var previous = w.Hand.new()
				previous.vacated = vacated
				if not previous._enter(w,id,int(row[2])) or not previous._apply(w,row): return false
				previous._commit(w)
				prior.append(previous.command)
				continue
		w._govern(w.nations[id],vacated)
	if prior.size() != earlier.size() or not _enter(w,cid,int(count)): return false
	if prior: command.append(prior)
	w.commands.append(command)
	return true


func _enter(w,cid,count):
	w.hand = self
	if w.player != cid:
		w.player = cid
		w.directive = {}
	prefix = count
	var c = w.nations[w.player]
	var serial = w.journal.serial
	if prefix: w._govern(c,vacated,prefix)
	if w.journal.serial-serial != prefix: return false
	for e in w.journal.pending[w.player]:
		if e.kind == "expand" or e.data.get("operation","")=="expand": attempted[e.data.region] = true
	checkpoint = {"local_state":w.local_state.duplicate(true),"country":c.duplicate(true),"owners":w.owners.duplicate(),"dice":w.dice,
		"serial":w.journal.serial,"entries":w.journal.pending[w.player].size(),
		"events":w.events[w.player].size(),"attempted":attempted.duplicate(),"directive":w.directive.duplicate()}
	if w.local_state:
		checkpoint.genesis = w.genesis
		checkpoint.evolution_state = w.evolution_state
		checkpoint.evolution_plan = w.evolution_plan
	command = ["hand",w.player,prefix,0,actions,false]
	return true


func problem(w,kind,t):
	if w.basis.custom_actions: return w.WorldBasis.Templates.problem_at(w,w.nations[w.player],kind,t,vacated,attempted)
	if kind not in ["explore","expand"] or not w.land.has(t): return "请点选地图上的地区"
	var c = w.nations[w.player]
	if w.owners.has(t): return "已归属"+w.nations[w.owners[t]].name
	if not w._open_frontier(c,t,vacated): return "撤守后暂不可进入"
	if not w.near[t].any(func(n): return w.owners.get(n) == w.player):
		if w.terrain_cycle and w.geography.near[t].any(func(n): return w.owners.get(n)==w.player):
			return "与本国共边，但当前没有可通行的路径"
		return "需要与本国领土共边"
	if w.geography.is_water(t):
		var issue = w.water_problem(c,kind,t)
		if issue: return issue
	if kind == "expand":
		if not c.explored.has(t): return "需先探索一次"
		if attempted.has(t): return "本年已尝试扩张"
	return cost_problem(w,c,kind)


func act(w,a):
	if w.hand != self or not a is Array or a.size() != 2: return false
	var c = w.nations[w.player]
	var v = a[1]
	if w.basis.custom_actions and w.basis.templates.has(a[0]):
		if not v is String or problem(w,a[0],v): return false
		var action = w.basis.templates[a[0]]
		w.WorldBasis.Templates.execute(w,c,a[0],v,{},"player")
		if action.type=="expand": attempted[v] = true
		actions.append(a.duplicate())
		return true
	match a[0]:
		"evolution":
			var changed = w.Changes.commit(w,v)
			if not changed.ok: return false
			a = ["evolution",changed.orders]
		"mobilize":
			if not w.mobilize(c,v,"player"): return false
			a = ["mobilize",int(v)]
		"invest":
			if not w._invest(c,v,1,{},"player"): return false
		"explore","expand":
			if not v is String or problem(w,a[0],v): return false
			var neighbors = []
			var choice = {"coastal":w.geography.regions[w.geography.index[v]].coast,
				"support":w._support(c.id,v,neighbors),"neighbors":neighbors,"traits":{}}
			w._field(c,a[0],v,choice,"player")
			if a[0] == "expand": attempted[v] = true
		"shares":
			if not w.Economy.valid(v,w.production.ids.size()) or v == c.shares: return false
			c.shares = v.map(func(n): return int(n))
		"directive":
			if not v is Array or v.size() != 3 or v[0] not in ["","rest"]+w.basis.enabled(): return false
			if not w._whole(v[1],1,1000) or not w._whole(v[2],0,99999): return false
			w.directive = {"mode":v[0],"until":w.turn+int(v[1]),"population":int(v[2])} if v[0] else {}
		_: return false
	if a[0] == "shares": a = ["shares",c.shares]
	if a[0] == "directive": a = ["directive",[v[0],int(v[1]),int(v[2])]]
	actions.append(a.duplicate(true))
	return true


func undo(w):
	if w.hand != self or actions.size() <= locked: return false
	var prior = actions.slice(0,actions.size()-1)
	actions.clear()
	w.nations[w.player] = checkpoint.country.duplicate(true)
	w.owners = checkpoint.owners.duplicate()
	w.local_state = checkpoint.local_state.duplicate(true)
	if checkpoint.has("evolution_plan"):
		w.genesis = checkpoint.genesis
		w.Changes.install(w,checkpoint.evolution_state,checkpoint.evolution_plan)
	w.dice = checkpoint.dice
	w.journal.serial = checkpoint.serial
	w.journal.pending[w.player].resize(checkpoint.entries)
	w.events[w.player].resize(checkpoint.events)
	w.directive = checkpoint.directive.duplicate()
	attempted = checkpoint.attempted.duplicate()
	for a in prior:
		if not act(w,a): return false
	return true


func _commit(w):
	var c = w.nations[w.player]
	c.decision = "玩家手动安排"
	w.journal.plan(c,checkpoint.country.shares,{"capacity":w.economy.capacity(c.land,w.land)},"player")
	if w.directive != checkpoint.directive:
		var text = "撤销国策。"
		if w.directive:
			var d = w.directive
			text = "颁布国策「%s」，次年起至第 %d 年" % [title(w,d.mode),d.until]
			if d.population: text += "，仅在人口不足 %d 时生效" % d.population
			text += "。"
		w.journal.note(c.id,"custom","policy","player",{"summary":text},"",{"rule":"policy.issue"})
	command[5] = true


func finish(w):
	if w.hand != self: return
	_commit(w)
	for i in range(w.order.find(w.player)+1,w.order.size()):
		w._govern(w.nations[w.order[i]],vacated)
	w.hand = null
	w.close_year()


static func valid(w,row):
	return row is Array and row.size() in [6,7] and row[0] == "hand" and row[1] in w.order and \
		w._whole(row[2],0,1000000) and row[4] is Array and w._whole(row[3],0,row[4].size()) and row[5] is bool


func _apply(w,row):
	for a in row[4]:
		if not act(w,a): return false
	locked = int(row[3])
	command[3] = locked
	return true


static func replay(w,row):
	if not valid(w,row): return false
	var turn = w.Hand.new()
	if not turn.begin(w,row[1],row[2],row[6] if row.size()==7 else []): return false
	if not turn._apply(w,row): return false
	if row[5]: turn.finish(w)
	return true
