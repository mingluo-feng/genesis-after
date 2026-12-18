extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Records = preload("res://game/history/records.gd")
const Writer = preload("res://game/history/annual_report.gd")
const Links = preload("res://game/history/history_links.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
var numeric = RegEx.create_from_string("[0-9]+(?:\\.[0-9]+)?")
var citations = RegEx.create_from_string("〔([0-9]+\\.[0-9]+)〕|← ([0-9]+\\.[0-9]+)")
var before_count = 0
var after_count = 0
var lead_count = 0
var events = 0
var sample = []
var coverage = {}


func _numbers(text):
	return numeric.search_all(citations.sub(text,"",true)).size()


func _count(w,cid,n,valid):
	var pages = w.journal.pages
	var entries = pages[n][cid]
	var old = C.full_report(w,cid,n)
	var current = C.report(w,cid,n)
	var lead = C.annual(pages,cid,n)
	assert(lead and current.get_slice("\n",0) == old.get_slice("\n",0))
	var dated = C.annual(w.journal.reports,cid,n,false,C.national_voice(w,cid,n))
	assert(current.split("\n",true,1)[1].begins_with(dated.text+"\n") and dated.anchor==lead.anchor and lead.anchor in lead.sources)
	assert(lead.pen and lead.anchor == C.annual(pages,cid,n,true).anchor)
	assert(lead.text.length() > 0 and not current.contains("{") and not current.contains("}"))
	assert(C.headline(pages,cid,n) and current == C.report(w,cid,n))
	assert(not lead.note or current.contains("史评　"+lead.note))
	assert(lead.sources.all(func(id): return valid.has(id)))
	for hit in citations.search_all(current):
		var ref = hit.get_string(1)+hit.get_string(2)
		assert(ref in valid,str([cid,n,ref]))
	var lines = Array(current.split("\n")).filter(func(line): return line.begins_with("〔"))
	assert(lines.size() == entries.size())
	for i in entries.size():
		var e = entries[i]
		assert(lines[i].begins_with("〔"+C.ref_no(e)+"〕"))
		assert(old.contains(C.describe(e,w.reports[cid].annals)))
		if e.source:
			var prior = e.source.split("/")
			assert(lines[i].contains("← %d.%02d" % [int(prior[1]),int(prior[2])]))
		events += 1
	if n:
		before_count += _numbers(old)
		after_count += _numbers(current)
		lead_count += _numbers(lead.text)
		sample.append("## "+current.get_slice("\n",0)+"\n\n### 原文\n\n"+old.split("\n",true,1)[1].replace("\n","\n\n")+"\n\n### 改写\n\n"+current.split("\n",true,1)[1].replace("\n","\n\n"))
	if not coverage.has(cid): coverage[cid] = {}
	coverage[cid][lead.key] = coverage[cid].get(lead.key,0)+1
	return lead


func _checked(w):
	var results = {}
	var refs = {}
	for cid in w.order:
		refs[cid] = {}
		results[cid] = []
	for n in w.journal.pages.size():
		for cid in w.order:
			for e in w.journal.pages[n][cid]:
				refs[cid][e.id] = true
				refs[cid][C.ref_no(e)] = true
			results[cid].append(_count(w,cid,n,refs[cid]))
	for cid in w.order:
		print(cid," ",coverage[cid])
	print("REPORTS ",sample.size()," events ",events," numbers ",before_count," -> ",after_count," lead ",lead_count)
	assert(events == 872 and sample.size() == 300 and after_count*2 < before_count)
	assert(results.chong[1].text.contains("枫谷") and "我" in results.chong[1].text)
	var prior = C.source_annual(w.journal.pages,"chong",1)
	assert(prior.key == "growth_after_claim" and prior.note.contains("伤口和新生"))
	for seq in [11,12,23,24]:
		assert(w.journal.world+"/1/"+str(seq) in prior.sources)
	assert(results.leviathan[1].key == "half" and results.leviathan[4].key == "final_fallow")
	assert(results.leviathan[4].text.contains("3年") and "胜利纪要" in results.leviathan[4].text)
	for n in range(5,61):
		assert(results.leviathan[n].reader == "leviathan" and "仍无在册人口" in results.leviathan[n].text)
	assert(results.mingmingming[5].key == "famine" and results.mingmingming[7].key == "empty_break")
	assert(results.mingmingming[14].key == "empty_count")
	assert(results.tuomatou[19].key == "one_each" and results.tuomatou[19].text.contains("北关"))
	assert(results.niciyuan[23].key == "research_result" and results.niciyuan[24].key == "first_use")
	for pair in [["chong",1],["leviathan",4],["tuomatou",19],["niciyuan",23],["mingmingming",7]]:
		print(results[pair[0]][pair[1]].text)
	return results


func _replay(w,results):
	var pages = w.journal.pages
	var saved = Records.restore(Records.store(w))
	var cut = Writer.new()
	for n in [60,24,23,19,7,4,1,0]:
		var prefix = pages.slice(0,n+1,true)
		for cid in w.order:
			assert(cut.compose(prefix,cid,n,cid) == C.source_annual(prefix,cid,n))
			assert(C.annual(prefix,cid,n) == results[cid][n])
			assert(C.annual(saved.journal.pages,cid,n) == results[cid][n])
			assert(C.annual(pages,cid,n) == results[cid][n])
	var fork = Records.branch(w,21,"0123456789abcdef")
	for i in 8: fork.step()
	var isolated = Writer.new()
	for n in [21,22,29]:
		for cid in w.order:
			var copy = C.annual(fork.journal.pages,cid,n)
			assert(C.source_annual(fork.journal.pages,cid,n) == isolated.compose(fork.journal.pages,cid,n,cid))
			assert(copy == C.annual(fork.journal.pages.slice(0,n+1,true),cid,n))
			if n == 21: assert(copy == results[cid][n])
			else: assert(copy.anchor.begins_with(fork.journal.line+"/"))
			assert(C.annual(pages,cid,n) == results[cid][n])
	return true


func _incremental(w):
	var pages = w.journal.pages
	var g = Links.new().build(pages,0)
	var book = Materials.new().build(g)
	for n in range(1,pages.size()):
		g.append_sealed(pages,n)
		book.append_sealed()
	var all = Links.new().build(pages,60)
	assert(all.by_year == g.by_year and all.incoming == g.incoming and all.outgoing == g.outgoing)
	assert(book.items == Materials.new().build(all).items)
	return true


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for n in 60: w.step()
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	var results = _checked(w)
	assert(results and _incremental(w) and _replay(w,results))
	assert(stamp == Records.fingerprint(w) and JSON.stringify(w.journal.pages) == pages)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var out = FileAccess.open(args[args.find("--capture")+1].path_join("annual-comparison.md"),FileAccess.WRITE)
		out.store_line("# 五国六十年逐年战报对照\n\n固定样本 industry-0，建国元年至六十年。旧稿与新稿读取同一批封存记录。\n\n"+"\n\n".join(sample))
		out.close()
		out = FileAccess.open(args[args.find("--capture")+1].path_join("annual-excerpts.md"),FileAccess.WRITE)
		out.store_line("# 五国年度战报试读\n\n第三阶段试算，取自 `industry-0` 同一批封存记录。每国选一年，按年份排列。原文与改写共用一份报头。标为史评的行只表达阅读视角。\n")
		for pair in [["chong",1],["leviathan",4],["mingmingming",7],["tuomatou",19],["niciyuan",23]]:
			out.store_line(sample[(pair[1]-1)*w.order.size()+w.order.find(pair[0])]+"\n")
		out.close()
	print("ANNUAL REPORT PASS")
	quit()
