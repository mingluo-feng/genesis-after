extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const Proof = preload("res://game/history/event_evidence.gd")
const Reader = preload("res://game/history/ui/evidence_reader.gd")
const C = preload("res://game/history/chronicle.gd")
const Records = preload("res://game/history/records.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")


func _init():
	var live = Sim.new()
	live.start("云海")
	for n in 100: live.step()
	assert(_audit(live))
	var w = Sim.new()
	w.start_history_demo()
	for n in 60:
		w.step()
	assert(_audit(w))
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	var stored = Records.restore(Records.store(w))
	assert(stored and stored.journal.pages == w.journal.pages)
	var fork = Records.branch(w,4)
	fork.step()
	assert(fork.journal.pages.slice(0,5) == w.journal.pages.slice(0,5))
	assert(fork.history[5] == w.history[5] and _audit(fork))
	assert(Records.restore(Records.store(fork)).journal.pages == fork.journal.pages)
	assert(stamp == Records.fingerprint(w) and pages == JSON.stringify(w.journal.pages))
	assert(_custom())
	print("EVIDENCE PASS")
	quit()


func _audit(w):
	var total = 0
	var plans = 0
	var repeats = 0
	var affected = {}
	var accounts = {}
	for cid in w.order:
		accounts[cid] = {}
	for n in w.journal.pages.size():
		for cid in w.order:
			var closing = w.history[n].nations[cid]
			var balances = accounts[cid]
			var decisions = 0
			for e in w.journal.pages[n][cid]:
				var proof = e.evidence
				assert(proof.version == w.cfg.rules_version and proof.rule and proof.parties[0] == cid)
				assert(Proof.problem(proof.accounts) == "")
				for key in proof.accounts:
					var row = proof.accounts[key]
					assert(is_equal_approx(row.before,balances.get(key,0)),str([n,cid,key,row]))
					var expected = row.before
					for change in row.flows.values():
						expected += change
					assert(w.economy.quant(expected) == w.economy.quant(row.after))
					balances[key] = row.after
					total += 1
				if Reader.TITLES.has(e.kind):
					assert(not Reader.sections(e,w.races).is_empty())
				if e.kind in ["explore","expand"]:
					assert(proof.environment.region == e.data.region)
					assert(proof.environment.coastal == w.geography.regions[w.geography.index[e.data.region]].coast)
					assert(proof.decision.eligible.has(e.data.region))
					for name in proof.decision.eligible:
						var site = proof.decision.eligible[name]
						assert(site.terrain == w.land[name] and site.coastal == w.geography.regions[w.geography.index[name]].coast)
					assert(Reader.site(e).size() > 0)
					for preference in proof.traits:
						assert(w.preferences[cid].has(preference))
						var effect = proof.traits[preference]
						assert(effect.without in proof.decision.eligible)
						assert(effect.changed == (effect.without != e.data.region))
						if effect.changed:
							affected[preference] = affected.get(preference,0)+1
				elif e.kind == "settlement":
					var d = e.data
					var b = closing.balance
					assert(proof.environment.capacity == w.economy.capacity(closing.land,w.land))
					assert(proof.inputs.active == b.active and proof.inputs.power == b.power)
					var u = proof.inputs.upgrade
					if proof.inputs.get("regional",false):
						assert(u.total == u.basic+u.extra.get("bonus",0))
						assert(b.flows.births == b.born and b.flows.deaths == b.natural_deaths+b.lost)
					else:
						assert(u.total == u.roll+u.bonus)
					assert(proof.accounts.food.flows["实际口粮"] == w.economy.quant(d.short-d.eat))
					assert(proof.inputs.storage == b.pop*w.economy.p.storagePerPerson)
					assert(proof.inputs.yieldPerField == w.terrain["平原"]["yield"].food+d.before.level*w.economy.p.foodPerDiscovery)
				elif e.kind in ["famine","growth","overflow","discovery","effective"]:
					assert(proof.accounts.is_empty() and e.source != "")
				if proof.decision.has("options"):
					decisions += 1
					assert(_policy(proof.decision,closing.shares))
					if e.kind == "plan": plans += 1
					else: repeats += 1
			assert(decisions == int(n > 0 and w.history[n-1].nations[cid].pop > 0))
			for key in ["pop","food","ore","beast","points","moves","tech","rule","culture","ap","research","level"]:
				assert(is_equal_approx(balances.get(key,0),closing[key]),str([cid,n,key]))
			assert(balances.land == closing.land.size() and balances.limit == w._cap(closing))
	print("LEDGER ",total," rows, ",plans," new plans, ",repeats," repeated, site changes ",affected)
	if w.history.size() == 61:
		assert(affected == {"coastal":15,"support_first":12})
		var choice = w.journal.pages[2].tuomatou.filter(func(e): return e.seq == 3)[0]
		assert(choice.data.region == "云川" and choice.evidence.traits.coastal.without == "龙原")
	return total > 0 and plans > 0 and repeats > 0


func _policy(p,shares):
	var best = []
	var winner
	for opt in p.options:
		var safe = p.food+opt.net >= p.reserve
		assert(opt.safe == safe)
		var rank = [int(safe),opt.net if p.growing or not safe else 0,-opt.idle,-opt.distance,opt.net]
		if p.get("prefer_target",false) and safe and not p.growing:
			rank = [1,0,-opt.distance,-opt.idle,opt.net]
		if best.is_empty() or rank > best:
			best = rank
			winner = opt.shares
	return winner == p.chosen and winner == shares


func _custom():
	var w = Sim.new()
	var custom = w.races.chong.duplicate(true)
	custom.id = Packs.new_id()
	custom.field_preferences = {"coastal":true,"support_first":true}
	assert(w.configure({custom.id:custom,"leviathan":w.races.leviathan}))
	assert(w.preferences[custom.id].size() == 2)
	custom.field_preferences.coastal = 1
	assert(Packs.problem(custom,w.catalog.templates.keys()) != "")
	w.start("custom-trace")
	for n in 3: w.step()
	assert(Records.restore(Records.store(w)).journal.pages == w.journal.pages)
	var j = w.journal
	var rows = {"salt":Proof.account(3,4,{"盐田":2,"分配":-1},"海盐")}
	assert(j.custom(custom.id,"salt.harvest","采盐",{"salt":Proof.account(1,5,{"盐田":2})}) == "")
	assert(j.custom(custom.id,"salt.harvest","采盐",rows,{}, {},["missing"]) == "")
	assert(j.custom(custom.id,"salt.harvest","伪造〔2.05〕",rows) == "")
	assert(Proof.problem({"salt":Proof.account(1,INF,{})}) != "")
	assert(Proof.problem({"salt":Proof.account(1,1,{"盐田":NAN})}) != "")
	assert(j.serial == 0 and j.pending[custom.id].is_empty())
	var id = j.custom(custom.id,"salt.harvest","采盐入库。",rows,{"地貌":"盐滩"},{"晒盐":2},["leviathan"])
	assert(id and j.serial == 1)
	rows.salt.after = 9
	w.step()
	var e = j.pages[4][custom.id][0]
	assert(e.id == id and e.evidence.parties == [custom.id,"leviathan"])
	assert(e.evidence.accounts.salt.after == 4 and C.report(w,custom.id,4).contains("采盐入库"))
	var rendered = str(Reader.sections(e,w.races))
	return rendered.contains("海盐") and rendered.contains("盐滩") and rendered.contains("晒盐")
