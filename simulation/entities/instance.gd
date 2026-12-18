extends RefCounted
## 每个国家各持一份地区活动与遗留物。正式年度和独立试验共用同一套逐日规则。
const Behavior = preload("behavior.gd")
var rules
var body = {}
var sites = {}
var day = 0
var next_due = 0
var seed_key
var archive = []
var losses = []
var births = []
var deaths = 0
var conversions = []
# 绑定地表时只读年初存量，变化另交地块结算。null 表示独立地区遗留物。
var surface_changes = null
var hits = {}
var trace = null
var _excluded = {}
const Cycle = preload("cycle.gd")
var cycle


func _init(frozen,board,origin,units,key):
	rules = frozen.rules.duplicate(true)
	body = frozen.entity.get("entity",{}).duplicate(true)
	if rules.has("contact"):
		# 按种族筛选宿主。地区照常接触，特例也不能绕过明确的免疫名单。
		for sid in rules.contact.immune: _excluded[sid] = true
		for sid in frozen.get("immune_profiles",[]): _excluded[sid] = true
		if not rules.contact.get("affects_bodiless",false):
			for sid in frozen.get("bodiless",[]): _excluded[sid] = true
	cycle = Cycle.new(rules,body)
	seed_key = key
	sites = board.duplicate(true)
	for t in sites:
		var s = sites[t]
		s.near.sort()
		s.merge({"units":0,"extra_area":0,"energy":0,"due":0,"exposed":false,"activity":{}})
	sites[origin].units = units
	if units or body.get("initial"): cycle.attach(sites[origin])
	# 仅第一簇补足本地孕育门槛。额外覆盖面积不增加人口，也不传给新生晶簇。
	if units and rules.get("deposit",{}).get("initial_threshold"):
		var minimum = ceili(sites[origin].area*rules.birth.min_percent/100.0)
		sites[origin].extra_area = maxi(0,minimum-int(rules.deposit.area))
	if body and body.initial:
		sites[origin].activity[int(body.days)] = int(body.initial)


# 年初取样一次，仅调整本轮活动副本。单位数、在途活动、感染期限仍来自上期地区。
func apply_policy(policy):
	if body and not policy.get("随风移动",1): body.motion = "still"
	if body and not policy.get("沿途损毁",1): body.destroy = []
	if rules.has("birth") and policy.has("孕育效率"):
		var g = rules.birth
		g.daily_at_full = mini(int(g.cost),roundi(g.daily_at_full*policy["孕育效率"]/100.0))
	if body and policy.has("沉积效率"):
		body.per_visit = mini(1000000,roundi(body.per_visit*policy["沉积效率"]/100.0))
	cycle.configure(rules,body,policy)


static func strength(site):
	return site.activity.values().reduce(func(total,n): return total+n,0)


func density(s):
	if not rules.has("deposit"): return 0
	# 以千分比向下取整，刚好不足门槛时不会提前启动。
	return mini(1000,floori(1000.0*(s.units*int(rules.deposit.area)+s.extra_area)/s.area))


func _affected(s):
	var n = 0
	for sid in s.people:
		if not _excluded.has(sid): n += int(s.people[sid])
	return n


func request_stock(t,rule,amount,from_country=false,origins=[]):
	if not amount: return
	var by_rule = surface_changes.get_or_add(t,{})
	var key = ("国家/" if from_country else "实体/")+rule
	var request = by_rule.get_or_add(key,{"rule":key,"first":day,"amount":0,"count":0})
	if from_country: request.account = rule
	for origin in origins:
		var sources = request.get_or_add("origins",{})
		sources[origin] = sources.get(origin,0)+1
	request.last = day
	request.amount += amount
	request.count += 1


func advance():
	day += 1
	cycle.advance(self)


func totals():
	var row = {"living":0,"pending":0,"units":0,"inside":0,"active":0,"present":false}
	for s in sites.values():
		row.active += strength(s)
		for n in s.people.values(): row.living += int(n)
		if s.due: row.pending += _affected(s)
		row.units += s.units
	for entry in archive: row.inside += entry.count
	row.present = row.units > 0 or row.active > 0
	return row
