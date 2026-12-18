extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Groups = preload("res://labs/translator/records/benchmark/four_groups.gd")
const Materials = Source.Study.Materials
const Records = preload("res://game/history/records.gd")
var errors = 0
var checked = 0


func check(ok,label):
	checked += 1
	if not ok:
		push_error(label)
		errors += 1


func _stamp(w):
	return [Records.fingerprint(w),JSON.stringify(w.journal.pages).sha256_text(),JSON.stringify(w.history).sha256_text()]


func _packet(w,cid,n):
	var before = _stamp(w)
	var study = Source.Study.new().load_article(w,cid,Source.Article.annual(w,cid,n),w.master)
	var p = study.materials(w,n)
	check(not study.materials(w,n+1) and not study.materials(w,n-1),"仅限本篇")
	check(p==Materials.project(Materials.collect(w,cid,n)),"脱离研究界面重建一致")
	check(p.is_read_only() and p.evidence.is_read_only() and p.rows.values()[0].values.is_read_only(),"深层只读")
	for r in p.rows.values():
		var proof = p.evidence[r.ref]
		if r.scope=="快照":
			var real = w.history[n]
			for key in proof.path: real = real[key]
			check(real==proof.row and real==r.values,"沿快照路径回查 "+r.no)
			continue
		check(proof.country==cid and proof.round==n and proof.id==r.ref,"本国本年出处 "+r.no)
		if r.scope!="明细": continue
		var part = proof
		for key in r.path: part = part[key]
		if r.kind=="land": part = {r.path.back():part}
		if r.kind=="released": part = {"count":part}
		check(part==r.values,"沿原事件路径回查 "+r.no)
	var copied = JSON.parse_string(JSON.stringify(p))
	check(copied.rows.keys().size()==p.rows.size() and copied.rows.keys().all(func(id):return p.rows.has(id)),"导出后明细编号稳定")
	check(before==_stamp(w),"观察不写回世界")
	return p


func _cloud():
	var w = Source.Sim.new()
	w.start("云海")
	for i in 3: w.step()
	var cid = "leviathan"
	var p = _packet(w,cid,2)
	var detail = Groups.select_materials(p)
	var newborn = p.rows[detail.picks.B]
	check(newborn.kind=="birth" and newborn.values.species=="human" and newborn.values.count==1 and newborn.place=="雨溪","炉边家谱只取人类一人")
	check(p.rows[newborn.ref].values.people==202,"同一张全国结算")
	check(p.rows.values().any(func(r):return r.kind=="growth" and r.values.count==4 and r.values.receipt==newborn.ref),"全国四名新生包含这一人")
	check(p.rows[detail.picks.A].kind=="expand" and p.rows[detail.picks.D].kind=="explore","其他组选择独立")
	var same_page = Materials.collect(w,"mingmingming",2)
	var prior = Groups.select_years(same_page.entries).years.front().picks
	var split = Materials.project(same_page)
	var separate = Groups.select_materials(split).picks
	check(prior.D==prior.B and split.rows[separate.B].kind=="death" and
		split.rows[separate.D].kind=="discovery" and separate.D==prior.C,"同一张结算上的减员和研究不能互相加票")
	var source = Materials.collect(w,cid,2)
	source.names["雨溪"] = "归舟"
	var renamed = Materials.project(source)
	check(renamed.rows[newborn.id].text=="归舟的人类新生1人。" and renamed.rows[newborn.id].place=="雨溪","只换显示名")
	var local = source.entries[newborn.ref].evidence.inputs.local
	local.vitals.append(newborn.values.duplicate(true))
	check(Groups.select_materials(Materials.project(source)).picks.B==newborn.ref,"歧义时退回整单")
	source.entries[newborn.ref].country = "other"
	check(not Materials.project(source),"错国拒绝")
	var fork = Records.branch(w,2)
	fork.step()
	check(Materials.project(Materials.collect(fork,cid,2))==p,"分支保留分叉以前的出处")
	var future = Materials.project(Materials.collect(fork,cid,3))
	check(future.rows.keys().all(func(id):return id.begins_with(fork.journal.line+"/")),"分叉以后不借原编号")
	var legacy = Source.Sim.new()
	legacy.start_history_demo()
	legacy.step()
	check(not _packet(legacy,"tuomatou",1).rows.values().any(func(r):return r.scope=="明细"),"无地区封页不臆造细目")
	if "--long" in OS.get_cmdline_user_args():
		for i in 57: w.step()
		var stats = {"years":0,"details":0,"changed_b":0,"changed_d":0,"routes":0,"new_parent_b":0,"new_parent_d":0}
		for country in w.order:
			for n in range(1,61):
				var input = Materials.collect(w,country,n)
				var ledger = Materials.project(input)
				var old = Groups.select_years(input.entries).years.front().picks
				var picks = Groups.select_materials(ledger).picks
				check(picks.A==old.A and picks.C==old.C,"只改变种族提名粒度")
				check(picks.values().all(func(id):return ledger.rows.has(id)),"四组可查回原始事实")
				stats.years += 1
				if picks.B!=old.B: stats.changed_b += 1
				if picks.D!=old.D: stats.changed_d += 1
				if ledger.rows[picks.B].ref!=old.B: stats.new_parent_b += 1
				if ledger.rows[picks.D].ref!=old.D: stats.new_parent_d += 1
				for r in ledger.rows.values():
					if r.scope=="明细": stats.details += 1
					if r.kind in ["migration","food_transfer"]: stats.routes += 1
		print("MATERIAL STATS ",stats)


func _initialize():
	_cloud()
	var forest = Source.forest()
	var p = _packet(forest,forest.order.front(),1)
	var effects = p.rows.values().filter(func(r):return r.kind=="feedback")
	var used = effects.filter(func(r):return r.values.field=="灵气")
	check(used.size()==2 and is_equal_approx(used[0].values.actual+used[1].values.actual,9),"灵气只计两笔支取")
	check(effects.any(func(r):return r.values.rule=="提水" and r.values.actual==0 and r.values.issue),"保留零实变原因")
	var other = _packet(forest,forest.order[1],1)
	check(not other.rows.values().any(func(r):return r.kind=="feedback" and r.place=="落津"),"其他国家看不到落津地块反馈")
	for enabled in [true,false]:
		var w = Source.faith(enabled)
		var rows = _packet(w,"tuomatou",3).rows.values()
		check(rows.any(func(r):return r.kind=="foundation" and r.values.rule=="信仰消退"),"国家规律有独立快照出处")
		check(rows.any(func(r):return r.kind=="fall" and r.values.law=="信仰耗尽")==enabled,"规律输出与国家解体区分")
		check(rows.any(func(r):return r.kind=="released" and r.values.count==302)==enabled,"身份转出与死亡分开")
	print("MATERIALS checks ",checked," errors ",errors)
	quit(1 if errors else 0)
