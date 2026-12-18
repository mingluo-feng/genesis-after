extends RefCounted
## 战报、编年史和国史只读已封存的事件。区间两端均包含，不访问截止点之后的页。
const Ledger = preload("res://game/history/event_evidence.gd")
const Regional = preload("res://game/history/regional_report.gd")
const Entities = preload("res://text_core/records/entity_story.gd")
const STATS = {"pop":"人口上限","rule":"统治","tech":"科技","culture":"文化","ap":"行动力"}
static var _writer
static var _version = -1
const Library = preload("res://game/narrative/narrative_pack.gd")
const Editions = preload("res://text_core/editions.gd")
const Article = preload("res://text_core/game_article.gd")
const YearDraft = preload("res://text_core/year_draft.gd")
const Receipts = preload("res://text_core/records/receipts.gd")
const SettlementHistory = preload("res://text_core/settlement_history.gd")


static func author():
	if not _writer or _version != Library.version:
		_writer = preload("res://game/history/annual_report.gd").new(Library.installed())
		_version = Library.version
	return _writer


static func allocation(d,values):
	var parts = []
	for i in values.size(): parts.append("%s %d%%" % [d.sectors[i],values[i]])
	return "、".join(parts)


static func num(value):
	return String.num(value,6).trim_suffix(".0")


static func year(n):
	if n == 0: return "建国之初"
	if n == 1: return "元年"
	if n >= 10000: return str(n)+"年"
	var digits = "零一二三四五六七八九"
	var units = ["千","百","十",""]
	var text = ""
	var zero = false
	for i in 4:
		var digit = int(n / pow(10,3-i)) % 10
		if digit == 0:
			zero = not text.is_empty()
			continue
		if zero: text += "零"
		zero = false
		if not (digit == 1 and i == 2 and text.is_empty()):
			text += digits[digit]
		text += units[i]
	return text+"年"


# 从正在查阅的年末快照取建国轮次。各国纪年不受世界起始年影响。
static func national_voice(w,cid,n,base=false):
	var state = w.history[n].nations[cid]
	var annals = w.reports[cid].get("annals",{})
	var voice = {"calendar":annals.get("calendar","建国")} if base else annals.duplicate()
	voice.founding = state.get("established",0)
	if state.has("awaiting"): voice.founding = -1
	var cal = preload("res://game/history/world_calendar.gd").from_creation(w.creation)
	if cal.countries.has(cid): voice.calendar = cal.countries[cid]
	return voice


static func date(n,voice={}):
	if voice.has("founding"):
		if voice.founding<0 or n<voice.founding: return "待建国"
		return voice.get("calendar","建国")+year(n-voice.founding+1)
	return voice.get("calendar","建国")+year(n) if n else voice.get("origin",year(0))


static func period(first,last,voice={}):
	if first == last: return date(first,voice)
	if voice.has("founding"):
		if voice.founding<0: return "待建国"
		return date(first,voice)+"至"+year(last-voice.founding+1)
	if first == 0 and last == 1: return date(1,voice)
	return (voice.get("calendar","建国")+"之初" if first == 0 else date(first,voice))+"至"+year(last)


static func era_dates(era,voice={}):
	if era.kind == "zero":
		return date(era.start,voice)
	return period(era.start,era.stop,voice)


static func founding_entry(pages,cid,cutoff):
	return preload("res://game/history/eras.gd").founding_entry(pages,cid,cutoff)


static func chapters(pages,cid,cutoff,voice={}):
	var spans = preload("res://game/history/eras.gd").divide(pages,cid,cutoff)
	for era in spans:
		var tag = era.kind
		if tag == "terrain":
			tag = {"平原":"plain","山地":"mountain","森林":"forest","水域":"water"}.get(era.anchor.data.terrain,tag)
		era.title = voice.get("titles",{}).get(tag,era.title)
	return spans


static func turning_point(era):
	return era.reason+"〔"+ref_no(era.anchor)+"〕"


static func ref_no(e):
	return "%d.%02d" % [e.round,e.seq]


# 灭国后该国的封页为空，查末次记录时不越过观察截止年。
static func last_year(pages,cid,n):
	if pages[n][cid]: return n
	# 待建国期间可能连续多页没有记录，不能从开局直接二分末年。
	if pages[0][cid][0].kind=="custom":
		for i in range(n-1,0,-1):
			if pages[i][cid]: return i
		return 0
	var low = 0
	var high = n
	while high-low > 1:
		var mid = (low+high) >> 1
		if pages[mid][cid]: low = mid
		else: high = mid
	return low


static func point(pages,cid,n):
	n = last_year(pages,cid,n)
	for e in pages[n][cid]:
		if e.kind == "settlement":
			if pages[n][cid].back().kind != "fall": return e.data
			var end = e.data.duplicate()
			end.land = 0
			return end
		if e.kind == "founded":
			return {"after":{"pop":e.data.pop,"food":e.data.food,"ore":e.data.ore,"research":0,"level":0},"land":1}
	return {}


static func describe(e,voice={}):
	var d = e.data
	if e.kind=="entity": return d.summary
	if e.kind == "settlement" and e.evidence.inputs.get("local"):
		return Regional.settlement(e,false)
	if e.evidence.version == "evolution-9":
		match e.kind:
			"expand": return Regional.expansion(d,e.evidence.inputs)
			"growth": return "本年出生 %d 人。" % d.born
			"famine": return "缺粮 %d，饥荒减员 %d 人。" % [d.short,d.lost]
	if e.kind == "expand" and d.success and voice.has("expand"):
		return voice.expand.format({"place":d.region+d.terrain,"cost":num(Ledger.expansion_food(d)),"sent":int(Ledger.dispatched(d))})
	if e.kind == "famine" and voice.has("hunger"):
		return voice.hunger.format({"lost":int(d.lost),"short":num(d.short),"pop":int(d.after)})
	if e.kind == "discovery" and voice.has("advance"):
		return voice.advance.format({"level":int(d.after),"research":num(d.research)})
	match e.kind:
		"fall":
			if e.evidence.inputs.get("reason") == "lost_primary":
				return e.evidence.inputs.get("primary_name","主体族")+"人数未能独居全国第一，国家灭亡。故都%s在内的 %d 区成为无主地。" % [d.region,d.regions.size()]
			return "年末人口归零，国家灭亡。故都%s在内的 %d 区成为无主地。" % [d.region,d.regions.size()]
		"custom","hold": return Receipts.action(e) if Receipts.is_action(e) else Receipts.sentence(d.summary)
		"retreat":
			return "%s，撤出%s%s，领地 %d → %d 区。" % [d.reason,d.region,d.terrain,d.before.land,d.after.land]+Regional.retained(e.evidence.accounts)
		"founded":
			return "定都于%s%s，人口 %d，存粮 %s，存矿 %s。" % [d.region,d.terrain,d.pop,num(d.food),num(d.ore)]
		"invest":
			return "投入 %d 点，%s %d → %d。" % [d.cost,d.get("title",STATS.get(d.stat,d.stat)),d.before,d.after]
		"plan":
			if d.has("sectors"): return "产业分配为"+allocation(d,d.after)+"。"+d.reason+"。"
			if d.before == d.after: return "维持农／工／研比例 %d／%d／%d（%%）。" % d.after
			return "调整农／工／研比例，从 %d／%d／%d 改为 %d／%d／%d（%%）。%s。" % (d.before+d.after+[d.reason])
		"explore","expand":
			var action = "探索" if e.kind == "explore" else "扩张"
			var changes = []
			for pair in [["pop","人口"],["land","领地"],["food","粮"],["ore","矿"],["beast","驼兽"]]:
				var diff = d.after[pair[0]] - d.before[pair[0]]
				if diff != 0:
					changes.append(pair[1]+(" +" if diff > 0 else " ")+num(diff))
			var tail = "，"+"，".join(changes) if not changes.is_empty() else ""
			if e.evidence.inputs.has("origin"):
				tail = "，折损来自%s的%s 人" % [e.evidence.inputs.origin,Regional.residents(e.evidence.inputs.residents)]
			return "%s%s%s%s%s。" % [action,d.region,d.terrain,"成功" if d.success else "失败",tail]
		"settlement":
			var line = "产粮 %s，口粮 %s，增长耗粮 %s，余粮 %s。产矿 %s，农研耗矿 %s，余矿 %s。研究 +%s。" % [
				num(d.harvest),num(d.eat),num(d.paid),num(d.after.food),num(d.mined),num(d.tools+d.study_cost),num(d.after.ore),num(d.study)]
			if not d.limits.is_empty():
				line += "、".join(d.limits)+"。"
			return line
		"growth": return "人口增长 %d → %d，耗粮 %s。" % [d.before,d.after,num(d.paid)]
		"famine": return "缺粮 %s，饥荒减员 %d，人口 %d → %d。" % [num(d.short),d.lost,d.before,d.after]
		"overflow": return "粮仓满溢，损失 %s 粮。" % num(d.food)
		"discovery": return "研究累计 %s，农业改良达到 %d 级，%s起生效。" % [num(d.research),d.after,year(d.effective_round)]
		"effective": return "%d 级农业改良开始生效。" % d.level
	return ""


static func headline(pages,cid,n,base=false):
	if not pages[n][cid]: return "已于第 %d 年灭亡" % last_year(pages,cid,n)
	if pages[n][cid][0].kind=="entity":
		var data = pages[n][cid][0].evidence.inputs.entities[0]
		if data.has("fell"): return "人口归零，国家灭亡"
		return "%s · %d 地"%[data.deposit if data.deposit else data.entity,data.coverage.size() if data.deposit else data.visits.size()]
	if pages[n][cid].back().kind == "fall":
		if pages[n][cid].back().evidence.inputs.get("reason") == "lost_primary": return pages[n][cid].back().evidence.inputs.get("primary_name","主体族")+"失去主体地位，国家灭亡"
		return "人口归零，国家灭亡"
	for e in pages[n][cid]:
		if e.kind != "settlement" or not e.evidence.inputs.get("local"): continue
		var news = Regional.headline(pages[n][cid],e)
		if news: return news
	# 年份目录只需要主题与典故名，不必为整列年份执行译笔。
	var reader = pages[0][cid][0].civilization
	var translated = not base and reader not in author().custom
	var lead = source_annual(pages,cid,n,base or translated)
	if translated and _pair(pages,cid) and lead.key != "silent":
		lead.memory = author().recall(pages,cid,n,reader)
	if lead:
		if lead.memory: return "「"+lead.memory.name+"」"
		return {"growth_loss":"折损与新生","empty_fed":"口粮给足，年末空仓",
			"empty_break":"口粮重新给足","rising":"存粮增加","falling":"动用积粮","empty":"年末空仓",
			"final_fallow":"无收与断粮","research_result":"农业改良达标","full_effort":"转耕无收"}.get(lead.key,lead.label)
	return _old_headline(pages,cid,n)


static func _old_headline(pages,cid,n):
	if n == 0:
		return describe(pages[0][cid][0])
	var items = []
	var gain = 0
	var lost = 0
	var born = 0
	var missed = 0
	var scout = 0
	var shortfall = 0
	var plan = false
	for e in pages[n][cid]:
		var d = e.data
		match e.kind:
			"plan": plan = true
			"retreat": items.append("撤出"+d.region)
			"expand":
				gain += int(d.success)
				missed += int(not d.success)
			"explore":
				lost += d.before.pop-d.after.pop
				scout += int(d.success)
			"famine": shortfall += d.lost
			"growth": born += d.born
			"discovery": items.append("农业改良达 %d 级" % d.after)
			"effective": items.append("改良生效")
	if shortfall: items.append("缺粮减员 %d" % shortfall)
	if lost: items.append("探索损失 %d 人" % lost)
	if gain: items.append("拓地 %d 区" % gain)
	if born: items.append("新生 %d 人" % born)
	if plan: items.append("调整产业")
	if items.is_empty() and missed: items.append("扩张受阻")
	if items.is_empty() and scout: items.append("探索成功 %d 次" % scout)
	var closing = point(pages,cid,n)
	if closing.after.pop == 0: items.append("人口为零")
	if items.is_empty(): items.append("人口 %d，存粮 %s" % [closing.after.pop,num(closing.after.food)])
	return "  ·  ".join(items)


static func _pair(pages,cid):
	var reader = pages[0][cid][0].civilization
	# 玩家明确启用的叙事包单独生效。未选笔法时保留中性底稿和实际触发的种族句。
	return null if reader in author().custom else Editions.for_country(pages,cid)


static func annual(pages,cid,n,base=false,voice={}):
	if not pages[n][cid]: return {}
	if pages[0][cid][0].kind=="entity": return Entities.standalone(pages,cid,n,n,true)
	var reader = pages[0][cid][0].civilization
	var pair = null if base else _pair(pages,cid)
	if base or reader in author().custom: return source_annual(pages,cid,n,base)
	if not pair:
		var lead = source_annual(pages,cid,n,true)
		var name = pages[0][cid][0].evidence.inputs.get("country_name",cid)
		var result = Editions.render(null,Article.from_annual(pages,cid,name,n,lead))
		lead.text = result.text
		lead.pen = ""
		if result.has("packet"): lead.species_lines = result.packet.species.keep
		return lead
	var dates = _dates(voice)
	if dates: pair = pair.merged({"dates":dates})
	var cache = author().edition_cache(pages,cid,n,dates)
	for year_index in range(cache.leads.size(),n+1):
		if not pages[year_index][cid] or pages[year_index][cid][0].evidence.inputs.has("awaiting"):
			cache.leads.append({})
			continue
		var lead = source_annual(pages,cid,year_index,true)
		var row = Article.from_annual(pages,cid,pair.name,year_index,lead)
		var result = Editions.step(pair,row,cache.recent)
		lead.text = result.text
		if result.has("packet"): lead.species_lines = result.packet.species.keep
		lead.pen = result.pen
		lead.reader = reader
		# 典故作为独立旁注保留，导语及其锚点始终来自同一份中性底稿。
		if lead.key != "silent":
			lead.memory = author().recall(pages,cid,year_index,reader)
		cache.leads.append(lead)
	return cache.leads[n].duplicate(true)


static func source_annual(pages,cid,n,base=false):
	if not pages[n][cid]: return {}
	var lead = Receipts.annual(pages[n][cid],_regular_annual(pages,cid,n,base))
	var part = Entities.section(pages,cid,n,n,true)
	return Entities.attach(lead.duplicate(true),part,base,true) if part else lead


static func _regular_annual(pages,cid,n,base):
	var reader = "neutral" if base else pages[n][cid][0].civilization
	var lead = author().compose(pages,cid,n,reader)
	if not base: return lead
	if lead: return YearDraft.new().prepare(pages,cid,n,lead)
	# 没有适用题材时，仍可从本年封页生成有出处的导语。
	var entry = pages[n][cid].back()
	return {"key":entry.kind,"label":"本年纪事","text":_brief(entry,{}),"note":"",
		"sources":[entry.id],"anchor":entry.id,"reader":"neutral","memory":{}}


static func memories(pages,cid,first,last,reader,expand=false):
	return author().memories(pages,cid,first,last,reader,expand)


static func _brief(e,voice):
	var d = e.data
	match e.kind:
		"settlement":
			if e.evidence.inputs.get("local"): return Regional.settlement(e,true)
			if d.before.pop == 0 and d.after.pop == 0: return "年末封册。"
			var line = "年度收支　余粮 %s，存矿 %s。" % [num(d.after.food),num(d.after.ore)]
			if (d.short > 0 or d.harvest == 0) and not d.limits.is_empty():
				line += "、".join(d.limits)+"。"
			return line
		"invest": return d.get("title",STATS.get(d.stat,d.stat))+"提升至 %d。" % d.after
		"growth": return "新生 %d 人。" % d.born
		"famine": return "口粮缺 %s，饥荒减员 %d 人。" % [num(d.short),d.lost]
		"discovery": return "农业改良达到 %d 级，次年生效。" % d.after
		"founded": return "%s%s，初有 %d 人。" % [d.region,d.terrain,d.pop]
		"plan": return describe(e) if d.has("sectors") else ("维持农／工／研 %d／%d／%d（%%）。%s。" if d.before == d.after else "农／工／研改为 %d／%d／%d（%%）。%s。") % (d.after+[d.reason])
		"explore","expand":
			if e.evidence.version == "evolution-9": return describe(e,voice)
			var action = "探索" if e.kind == "explore" else "扩张至"
			var cost = Ledger.dispatched(d)
			var suffix = ("，折损 %d 人" if e.kind == "explore" else "，外派 %d 人") % cost if cost else ""
			return action+d.region+("成功" if d.success else "未果")+suffix+"。"
	return describe(e,voice)


static func report(w,cid,n,base=false):
	if cid not in w.order:
		var pages = Entities.pages_for(w,cid)
		if not pages[n][cid]: return Entities.name(w,cid)+"　·　"+Entities.date(n)+"\n观测已终止。"
		var entry = pages[n][cid][0]
		var lead = annual(pages,cid,n,base)
		return "%s　·　%s　%s\n%s\n〔%s〕%s"%[Entities.name(w,cid),Entities.date(n),lead.title,
			lead.text,ref_no(entry),Entities.details(entry.evidence.inputs.entities[0])]
	return _edition(w,cid,n,false,base)


# 原有逐项展开的版本，供导出、试读对照及查账使用。
static func full_report(w,cid,n):
	return _edition(w,cid,n,true)


static func _edition(w,cid,n,full,base=false):
	var pages = w.journal.reports
	var voice = national_voice(w,cid,n,base)
	if voice.founding<0: return w.races[cid].name+"　·　待建国\n尚未建国，暂无战报。"
	var reader = "neutral" if base else pages[0][cid][0].civilization
	var paper = "战报底稿" if base else author().custom.get(reader,w.reports[cid].title)
	var pack = null if base else w.races[cid].get("voice")
	if not paper.begins_with("《"): paper = "《"+paper+"》"
	var lines = ["%s  %s  ·  %s" % [paper,w.races[cid].name,date(n,voice)]]
	if reader in author().custom: lines[0] += "　·　自定义"
	if not pages[n][cid]:
		var last = pages[last_year(pages,cid,n)][cid].back()
		return lines[0]+"\n%s末国家灭亡，国史至此为止。〔%s〕" % [date(last.round,voice),ref_no(last)]
	var lead = {} if full else annual(pages,cid,n,base,voice)
	if lead:
		lines.append(lead.text)
		if lead.memory and not lead.memory.get("in_lead",false):
			lines.append("典故　「"+lead.memory.name+"」"+lead.memory.text)
		if lead.note: lines.append("史评　"+lead.note)
		if n>voice.founding and pages[n][cid][0].evidence.version == "evolution-9":
			var a = point(pages,cid,n-1)
			var b = point(pages,cid,n)
			lines.append("人口 %d → %d　领地 %d → %d 区　存粮 %d → %d" % [
				a.after.pop,b.after.pop,a.land,b.land,a.after.food,b.after.food])
		else:
			lines.append("——  本年实录  ——")
	elif n > voice.founding:
		var a = point(pages,cid,n-1)
		var b = point(pages,cid,n)
		if voice.has("account") and a.after.pop > 0:
			var born = 0
			for event in pages[n][cid]:
				if event.kind == "growth": born += event.data.born
			lines.append(voice.account.format({"food":num(b.after.food),"born":int(born),"pop":int(b.after.pop)}))
		lines.append("人口 %d → %d    领地 %d → %d    存粮 %s → %s" % [
			a.after.pop,b.after.pop,a.land,b.land,num(a.after.food),num(b.after.food)])
	var seen = {}
	for e in pages[n][cid]:
		var cause = ""
		if e.source != "":
			var source = e.source.split("/")
			cause = "  ← %s.%02d" % [source[1],int(source[2])]
		var quiet = lead and lead.key == "silent"
		var quote = preload("res://game/narrative/voice_pack.gd").quote(pack,e) if pack and not quiet else ""
		var aside = "  「"+quote+"」" if quote else ""
		var detail = _brief(e,voice) if lead else describe(e,voice)
		if e.kind == "founded" and e.evidence.inputs.has("residents"):
			detail += "居民　"+Regional.residents(e.evidence.inputs.residents)+"。"
		if e.kind == "settlement" and e.evidence.inputs.get("local"):
			var local = e.evidence.inputs.local
			if local.before.size() > 1 or local.after.size() > 1:
				detail += "各族年初至年末　"+Regional.census(local.before,local.after,local.names)+"。"
		if not base:
			var notes = Regional.notes(e,seen,lead.get("species_lines",[]))
			if notes: aside += "\n"+notes
		if e.actor == "player": detail = "【手操】"+detail
		if lead and lead.memory and e.id == lead.memory.anchor:
			detail += "　典出"
			for id in lead.memory.citations:
				var origin = id.split("/")
				detail += "〔%d.%02d〕" % [int(origin[1]),int(origin[2])]
		if lead and e.id == lead.anchor:
			var refs = []
			for id in lead.sources:
				if lead.memory and id in lead.memory.citations: continue
				var parts = id.split("/")
				if int(parts[1]) < n and id != e.source:
					refs.append("〔%d.%02d〕" % [int(parts[1]),int(parts[2])])
			if refs: detail += "　参见"+"".join(refs)
		lines.append("〔%s〕%s%s%s" % [ref_no(e),detail,cause,aside])
		for entity in e.evidence.inputs.get("entities",[]):
			lines.append(entity.name+"　"+Entities.details(entity))
	return "\n".join(lines)


static func statistics(pages,cid,start,stop):
	assert(0 <= start and start <= stop and stop < pages.size())
	var opening_year = start if pages[start][cid].any(func(e): return e.kind=="founded") else maxi(0,start-1)
	var a = point(pages,cid,opening_year)
	var b = point(pages,cid,stop)
	var v = {"start":start,"stop":stop,"opening":a,"closing":b,"born":0,"famine":0,
		"scouting":0,"settlers":0,"gains":0,"retreats":0,"released":0,"peak":a.after.pop,"peak_at":opening_year,
		"discoveries":[],"hunger":[],"first_gain":null,"last_gain":null,"zero":null,
		"overflow":0.0,"plans":0,"setback":null,"idle_farm":null}
	for n in range(start,stop+1):
		for e in pages[n][cid]:
			var d = e.data
			match e.kind:
				"plan": v.plans += 1
				"retreat": v.retreats += 1
				"fall":
					v.released += d.regions.size()
					if e.evidence.inputs.get("reason") == "lost_primary": v.lost_primary = e.evidence.inputs.get("primary_name","主体族")
				"growth": v.born += d.born
				"overflow": v.overflow += d.food
				"famine":
					v.famine += d.lost
					if v.hunger.is_empty() or v.hunger.back().end + 1 != n:
						v.hunger.append({"start":n,"end":n,"lost":0,"source":ref_no(e)})
					v.hunger.back().end = n
					v.hunger.back().lost += d.lost
				"explore":
					v.scouting += d.before.pop-d.after.pop
					if not d.success and not v.setback: v.setback = e
				"expand":
					if d.success:
						if v.first_gain == null: v.first_gain = e
						v.last_gain = e
						v.gains += d.after.land-d.before.land
						v.settlers += Ledger.dispatched(d)
				"discovery": v.discoveries.append(e)
				"settlement":
					if not v.idle_farm and d.before.pop > 0 and d.get("field_share",d.shares[0]) == 100 and d.harvest == 0 and d.idle > 0:
						v.idle_farm = e
					if d.after.pop > v.peak:
						v.peak = d.after.pop
						v.peak_at = n
					if d.after.pop == 0 and v.zero == null and a.after.pop > 0:
						v.zero = n
	return v


# 正式阅读和试读共用同一套选材、组段、证据与回退逻辑。底稿使用通用视角，保留本国纪年。
static func volume(pages,cid,start,stop,voice={},base=false):
	stop = last_year(pages,cid,stop)
	start = mini(start,stop)
	if pages[0][cid][0].kind=="entity": return Entities.standalone(pages,cid,start,stop,false)
	var v = _render_volume(pages,cid,start,stop,voice,base)
	v.species_notes = [] if base else Regional.history_notes(pages,cid,start,stop,func(n): return date(n,voice))
	if v.released:
		var e = pages[stop][cid].back()
		var line = "%s末，国家灭亡。故都%s与其余辖地一并成为无主地，共 %d 区。" % [date(stop,voice),e.data.region,v.released]
		if v.released == 1: line = "%s末，国家灭亡。仅存的都城%s成为无主地。" % [date(stop,voice),e.data.region]
		var item = {"title":"灭国","text":line,"refs":[e.id],"sources":[e.source,e.id],
			"topic":"fall","first":stop,"year":stop}
		v.text += "\n\n"+line
		v.paragraphs.append(item)
		v.passages.append({"items":[item],"text":line,"refs":item.refs,"sources":item.sources})
	return v


static func _dates(voice):
	if not voice.has("founding"): return {}
	return {"founding":voice.founding,"calendar":voice.get("calendar","建国")}


static func _render_volume(pages,cid,start,stop,voice,base):
	var reader = pages[0][cid][0].civilization
	var pair = null if base else _pair(pages,cid)
	if base or reader in author().custom: return source_volume(pages,cid,start,stop,voice,base)
	var dates = _dates(voice)
	if pair and dates: pair = pair.merged({"dates":dates})
	var v = source_volume(pages,cid,start,stop,dates,true)
	if dates and v.paragraphs.any(func(item): return item.topic=="receipts"):
		v.receipt_dates = {}
		for n in range(start,stop+1): v.receipt_dates[n] = date(n,dates)
	var name = pair.name if pair else pages[0][cid][0].evidence.inputs.get("country_name",cid)
	var row = Article.from_volume(pages,cid,name,v)
	var result = Editions.render(pair,row)
	v.pen = result.pen
	if result.has("packet"):
		v.species_lines = result.packet.species.keep
		v.style_sources = result.packet.sources.styles
		v.census_sources = result.packet.sources.census
	if not v.pen and result.text==row.text: return v
	v.text = result.text
	# 按整篇翻译。锚点与补充依据留在原段，译笔重排或合段时按底稿查证。
	var parts = Editions.paragraphs(result,v.passages.size())
	v.aligned = parts.size() == v.passages.size()
	if v.aligned:
		for i in parts.size(): v.passages[i].text = parts[i]
	return v


static func source_volume(pages,cid,start,stop,voice={},base=false):
	var v = _regular_volume(pages,cid,start,stop,voice,base)
	return Entities.attach(v,Entities.section(pages,cid,start,stop,false),base,false)


static func _regular_volume(pages,cid,start,stop,voice,base):
	var v = statistics(pages,cid,start,stop)
	if base and not v.released and SettlementHistory.new().build(v,pages,cid): return v
	if base: voice = _dates(voice)
	var chapter = author().chapter(pages,cid,start,stop,voice,"neutral" if base else "")
	v.form = chapter.get("form","纪事")
	v.paragraphs = chapter.get("paragraphs",[])
	v.passages = chapter.get("passages",[])
	v.title = chapter.title if v.paragraphs else _title(v)
	if v.form != "纪事" and start == 0 and stop > 0: v.title = v.form+" · "+v.title
	v.text = chapter.text if v.paragraphs else _story(v,pages,cid,voice)
	if base and not v.passages:
		var entry = pages[stop][cid].back()
		var item = {"title":v.title,"text":_brief(entry,{}),"refs":[entry.id],"sources":[entry.id],
			"topic":entry.kind,"first":stop,"year":stop}
		v.text = item.text
		v.paragraphs = [item]
		v.passages = [{"items":[item],"text":item.text,"refs":item.refs,"sources":item.sources}]
	return v


static func original_text(volume_data,pages,cid,voice={}):
	return _story(volume_data,pages,cid,voice)


static func _title(v):
	if v.stop == 0: return "定都"
	if v.get("lost_primary",false): return "主体族更替"
	if v.zero != null: return "人口归零"
	if v.opening.after.pop == 0: return "人口为零"
	if v.famine: return "饥荒与人口"
	if not v.discoveries.is_empty(): return "农业改良"
	if v.gains: return "新拓 %d 区" % v.gains
	if v.closing.after.pop > v.opening.after.pop: return "人口增长"
	return "守土"


static func _story(v,pages,cid,voice):
	var lines = []
	var a = v.opening
	var b = v.closing
	if v.start == 0:
		var first = pages[0][cid][0]
		lines.append(describe(first)+"〔%s〕" % ref_no(first))
	if v.stop == 0: return lines[0]
	if a.after.pop == 0:
		return "这段时期各年末记录的人口均为零。地图仍保留 %d 区领地。" % b.land
	if v.released:
		lines.append("灭国前辖地共 %d 区。" % v.released)
	elif v.retreats:
		lines.append("拓地 %d 次，撤出 %d 次，辖地由 %d 区变为 %d 区。" % [v.gains,v.retreats,a.land,b.land])
	elif v.gains:
		var f = v.first_gain
		var last = v.last_gain
		var end = "，%s又纳入%s%s" % [date(last.round,voice),last.data.region,last.data.terrain] if v.gains > 1 else ""
		var refs = "〔%s〕" % ref_no(f)
		if v.gains > 1:
			refs += "〔%s〕" % ref_no(last)
		var account = voice.get("gazette","疆域从 {start} 区增至 {end} 区。").format({
			"start":int(a.land),"end":int(b.land),"gain":int(v.gains),"sent":int(v.settlers)})
		lines.append(account)
		lines.append("%s纳入%s%s%s。%s" % [date(f.round,voice),f.data.region,f.data.terrain,end,refs])
	else:
		lines.append("疆域维持在 %d 区。" % b.land)
	if v.setback and (v.zero != null or not v.gains):
		var loss = v.setback
		lines.append("%s，探索%s%s失败，人口由 %d 降到 %d。〔%s〕" % [
			date(loss.round,voice),loss.data.region,loss.data.terrain,loss.data.before.pop,loss.data.after.pop,ref_no(loss)])
	if v.idle_farm:
		var idle = v.idle_farm
		lines.append("%s，全国生产力都投向农业，却没有收成。%s〔%s〕" % [
			date(idle.round,voice),"、".join(idle.data.limits)+"。" if not idle.data.limits.is_empty() else "",ref_no(idle)])
	var flows = []
	if v.born: flows.append("新增 %d 人" % v.born)
	if v.settlers: flows.append("扩张外派 %d 人" % v.settlers)
	if v.scouting: flows.append("探索损失 %d 人" % v.scouting)
	if v.famine: flows.append("缺粮减员 %d 人" % v.famine)
	if not flows.is_empty() and (not v.zero or v.gains or v.born):
		lines.append("，".join(flows)+"。期初 %d 人，期末 %d 人。" % [a.after.pop,b.after.pop])
	elif flows.is_empty():
		lines.append("人口维持在 %d 人。" % b.after.pop)
	for span in v.hunger:
		var years = period(span.start,span.end,voice)
		if span.start == span.end:
			var gap = point(pages,cid,span.start)
			lines.append("%s，结算前有 %s 粮，产粮 %s，口粮需 %s，缺口 %s，减员 %d 人。〔%s〕" % [
				years,num(gap.before.food),num(gap.harvest),num(gap.eat),num(gap.short),span.lost,span.source])
		else:
			lines.append("%s连续缺粮，合计减员 %d 人。〔%s〕" % [years,span.lost,span.source])
	if v.released:
		var cause = v.get("lost_primary","主体族")+"未能独居全国第一" if v.get("lost_primary",false) else "人口归零"
		lines.append("%s末%s，国家灭亡。" % [date(v.zero,voice),cause])
	elif v.zero != null:
		lines.append("%s末人口降至零，地图上仍保留 %d 区领地。" % [date(v.zero,voice),b.land])
		if v.stop > v.zero:
			lines.append("此后 %d 年，人口记录一直为零。" % (v.stop-v.zero))
	for e in v.discoveries:
		var when = "%s开始生效" % date(e.data.effective_round,voice) if e.data.effective_round <= v.stop else "将于次年生效"
		lines.append("%s研究积累到 %s，农业改良达到 %d 级，%s。〔%s〕" % [
			date(e.round,voice),num(e.data.research),e.data.after,when,ref_no(e)])
	if v.overflow > 0:
		lines.append("本期粮仓共溢出 %s 粮。" % num(v.overflow))
	return "\n".join(lines)
