extends RefCounted
## 卷首只接收已入卷的条目。选题用国家制度，时间、地点和数值取结构化史料，不解析文风句。
const C = preload("res://game/history/chronicle.gd")
const Charter = preload("charter.gd")
const FRONTIER = ["explore","expand","retreat"]
const VITALS = ["birth","death","conversion"]
const LABELS = {"founded":"建国","settlement":"岁末结算","migration":"迁居","food_transfer":"调粮",
	"feedback":"资源取用","land":"地貌变化","plan":"分工调整","released":"居民转归","famine":"饥荒",
	"fall":"国亡","discovery":"农业改良","effective":"农法施行","invest":"国政"}


# 摘取本笔中可用于归纳的字段。研究量只取本国确实写下的研究提名。
static func extract(r,packet,d):
	var fields = {"place":r.place,"name":packet.get("aliases",{}).get(r.place,r.place)}
	var v = r.values
	var e = packet.evidence[r.ref]
	match r.kind:
		"explore","expand": fields.success = v.success
		"birth","death","conversion":
			fields.sid = v.species
			fields.people = e.evidence.inputs.local.names.get(v.species,v.species)
			fields.count = v.count
		"invest":
			fields.stat = v.stat
			if v.has("title"): fields.stat_title = v.title
			fields.before = v.before
			fields.after = v.after
		"settlement":
			if d.nation.any(func(note):return note.topic=="study") and e.data.has("study"):
				fields.study = e.data.study
		"discovery": fields.level = v.after
		"effective": fields.level = v.level
		"land": fields.field = v.keys().front()
		"fall":
			fields.receipt = v.receipt
			if v.cause=="civil_rule" and v.law: fields.law = v.law
		"released":
			fields.receipt = r.ref
			fields.count = v.count
	return fields


# 同一笔事隔年又有另一族的补稿，不能把人数再加一遍。
static func merge(previous,lines):
	var facts = previous.duplicate()
	for line in lines:
		if facts.has(line.id) and facts[line.id].refs.size()>=line.refs.size(): continue
		var f = line.fact.duplicate()
		f.merge({"id":line.id,"no":line.no,"kind":line.kind,"year":line.year,"base":line.base,"refs":line.refs})
		facts[line.id] = f
	return facts


static func _order(a,b):
	if a.year!=b.year: return a.year<b.year
	if a.no!=b.no: return a.no.naturalnocasecmp_to(b.no)<0
	return a.id<b.id


static func _year(n):
	return C.year(n) if n<2 else "第"+C.year(n)


static func _number(n):
	return "一" if n==1 else C.year(n).trim_suffix("年")


static func _times(n):
	return "一次" if n==1 else "两次" if n==2 else C.year(n).trim_suffix("年")+"次"


static func _date(a,b):
	if b.year==a.year: return "同年"
	if b.year==a.year+1: return "次年"
	return _year(b.year)


static func _period(rows):
	var a = rows.front().year
	var b = rows.back().year
	return _year(a) if a==b else _year(a)+"至"+_year(b)


static func _part(rows,title,text,relation,weight):
	var refs = {}
	for r in rows:
		for id in r.refs: refs[id] = true
	return {"title":title,"text":text,"relation":relation,"ids":rows.map(func(r):return r.id),
		"refs":refs.keys(),"weight":weight}


static func _act(f):
	match f.kind:
		"explore": return "探明"+f.name if f.success else "探往"+f.name+"未成"
		"retreat": return "撤出"+f.name
		"expand":
			if not f.success: return "向"+f.name+"拓地未成"
			if f.refs.size()>1: return "在%s拓地未果后取得%s"%[_times(f.refs.size()-1),f.name]
			return "取得"+f.name
	return ""


static func _frontier(rows):
	var first = rows.front()
	var last = rows.back()
	if rows.size()==1:
		return _part(rows,_act(first),_year(first.year)+"，"+_act(first)+"。","单笔沿革",3)
	# 同地优先。跨地只按时间并列，不从先后推断路线或成因。
	for i in range(rows.size()-1,0,-1):
		var b = rows[i]
		for a in rows.slice(0,i):
			if not a.place or a.place!=b.place: continue
			var title = a.name+"沿革"
			var text = _year(a.year)+"，"+_act(a)+"。"+_date(a,b)+"，"+_act(b)+"。"
			if a.kind=="explore" and b.kind=="expand" and b.success:
				title = a.name+"探路与拓地"
				var lead = [a]
				var midway = rows.filter(func(r):return r.kind=="explore" and r.success and r.place!=a.place and r.year>a.year and r.year<b.year)
				text = _year(a.year)+"，"+_act(a)
				if midway:
					var other = midway.front()
					text += "，"+_date(a,other)+_act(other)
					lead.append(other)
				text += "。"
				if b.refs.size()>1:
					var attempts = _times(b.refs.size()-1)
					if midway: text += "向%s拓地，%s未果，直到%s才将它收入版图。"%[b.name,attempts,_year(b.year)]
					else: text += "向%s拓地%s未果，至%s方得其地。"%[b.name,attempts,_year(b.year)]
				else: text += _date(lead.back(),b)+"取得"+b.name+"。"
				var part = _part(lead+[b],title,text,"同地沿革",12)
				part.title_refs = a.refs+b.refs
				return part
			elif a.kind=="expand" and a.id in b.refs:
				title = b.name+"拓地记"
				text = "%s，向%s拓地未成，%s终于取得该地。"%[_year(a.year),a.name,_date(a,b)]
			return _part([a,b],title,text,"同地沿革",12)
	var title = first.name+"与"+last.name
	var text = _year(first.year)+"，"+_act(first)+"，"+_date(first,last)+_act(last)+"。"
	if first.kind=="expand" and last.kind=="expand" and first.success and last.success:
		title += "拓地记"
	elif first.kind=="retreat" and last.kind=="expand" and last.success:
		title = "撤出"+first.name+"，取得"+last.name
	elif first.kind=="explore" and last.kind=="explore":
		title = title+"探路记"
		if not first.success and last.success:
			text = "%s探往%s，未能探明。%s，探明了%s。"%[_year(first.year),first.name,_date(first,last),last.name]
		if rows.all(func(r):return r.kind=="explore" and not r.success):
			text = _period(rows)+"，先后探往%s，均未成功。"%("、".join(rows.map(func(r):return r.name)))
			return _part(rows,title,text,"历次探路",6)
	return _part([first,last],title,text,"异地纪年",6)


static func _people(rows):
	var first = rows.front()
	var sites = {}
	var counts = {"birth":0,"death":0,"conversion":0}
	var births = {}
	for r in rows:
		sites[r.place] = r.name
		counts[r.kind] += r.count
		if r.kind=="birth": births[r.place] = births.get(r.place,0)+r.count
	var names = sites.values()
	var places = "、".join(names) if names.size()<=3 else "%s、%s等%d地"%[names[0],names[1],names.size()]
	var parts = []
	if counts.birth: parts.append("新生%d人"%counts.birth)
	if counts.death: parts.append("死亡%d人"%counts.death)
	if counts.conversion: parts.append("被实体转化%d人"%counts.conversion)
	var subject = "生死簿" if parts.size()>1 else {"birth":"新生录","death":"亡故录","conversion":"转化记"}[first.kind]
	var title = (places if sites.size()<3 else _period(rows)+"诸地")+first.people+subject
	var text = "%s，本卷所载%s的%s共%s。"%[_period(rows),places,first.people,"、".join(parts)]
	if rows.size()==1: text = _year(first.year)+"，"+first.base
	elif parts.size()==1 and counts.birth and sites.size()>1:
		var distribution = {}
		for place in births: distribution.get_or_add(births[place],[]).append(sites[place])
		var amounts = distribution.keys()
		amounts.sort()
		amounts.reverse()
		var entries = []
		var lead = distribution[amounts.front()]
		if amounts.size()==1:
			title = "%s地各添%d名新生儿"%[_number(names.size()),amounts.front()]
		elif lead.size()==1:
			title = "%s等%s地添丁录"%[lead.front(),_number(names.size())]
			if names.size()<=3: title = "、".join(names)+"添丁记"
		else:
			title = "、".join(lead.slice(0,2))+"等地添丁录"
		for amount in amounts:
			var group = distribution[amount]
			entries.append("、".join(group)+("各" if group.size()>1 else "")+str(amount)+"人")
		text = "%s，本卷记下%d名%s新生儿，%s。"%[_period(rows),counts.birth,first.people,"，".join(entries)]
	return _part(rows,title,text,"同族人口分笔合计" if rows.size()>1 else "本族一笔",4+mini(rows.size(),5))


static func _invest(rows):
	var a = rows.front()
	var b = rows.back()
	var stat = a.get("stat_title",C.STATS.get(a.stat,a.stat))
	if a.stat=="pop":
		var cap = C.num(b.after)
		var end = "%s，人口上限由%s人调至%s人。"%[_year(b.year),C.num(b.before),cap]
		if rows.size()>1:
			end = "%s，本卷记有%s调整人口上限的投入，末次调整后为%s人。"%[_period(rows),_times(rows.size()),cap]
		return _part(rows,"人口上限调至"+cap+"人",end,"人口上限投入",5+rows.size())
	var title = "%s升至%s级"%[stat,C.num(b.after)]
	var text = "%s，%s由%s级升至%s级。"%[_period(rows),stat,C.num(a.before),C.num(b.after)]
	for i in rows.size():
		if rows[i].after<rows[i].before or (i and rows[i-1].after!=rows[i].before):
			return _part([b],_year(b.year)+stat+"投入",_year(b.year)+"，"+b.base,"仅列末笔",2)
	if rows.size()>1:
		text = "%s，%s经%s投入，由%s级升至%s级。"%[_period(rows),stat,_times(rows.size()),C.num(a.before),C.num(b.after)]
	return _part(rows,title,text,"同项投入，前后数值相接",5+rows.size())


static func _research(rows):
	var peak = rows.front()
	var total = 0.0
	for r in rows:
		total += r.study
		if r.study>peak.study: peak = r
	var title = _year(peak.year)+"研究纪要"
	var text = "%s，本卷所录研究增量合计%s。"%[_period(rows),C.num(total)]
	if rows.size()>1:
		var low = rows.front()
		for r in rows:
			if r.study<low.study: low = r
		if low.study<peak.study:
			var earlier = low if _order(low,peak) else peak
			var later = peak if earlier==low else low
			text += "其中%s新增%s，%s新增%s，两年相差%s。"%[_year(earlier.year),C.num(earlier.study),_year(later.year),C.num(later.study),C.num(peak.study-low.study)]
			if rows.size()>2 and rows.filter(func(r):return r.study==peak.study).size()==1:
				title = _year(peak.year)+"研究增量居首"
		else: text += "所录各年均新增%s。"%C.num(peak.study)
	return _part(rows,title,text,"入卷研究增量",6)


static func _single(f):
	var title = f.name+LABELS.get(f.kind,"纪事")
	var text = _year(f.year)+"，"+f.base
	if f.kind=="land": title = f.name+{"road":"道路","soil":"地力","cleared":"开垦"}.get(f.field,"地貌")+"记"
	if f.kind=="discovery": title = "农业改良达%d级"%f.level
	if f.kind=="effective":
		title = "%d级农法施行"%f.level
		text = "%s，%d级农业改良开始施行。"%[_year(f.year),f.level]
	if f.kind=="fall" and f.get("law"): title = f.law+"与解体"
	return _part([f],title,text,"单笔纪事",2)


static func _topics(rows):
	var groups = {}
	var parts = []
	var used = {}
	for b in rows:
		if b.kind not in ["fall","effective"]: continue
		for a in rows:
			if b.kind=="effective" and a.kind=="discovery" and a.id in b.refs and a.level==b.level and a.year<=b.year:
				var text = "%s，农业改良达到%d级，%s开始施行。"%[_year(a.year),a.level,_date(a,b)]
				parts.append(_part([a,b],_number(a.level)+"级农法施行记",text,"研究与施行的直接出处",14))
			elif b.kind=="fall" and a.kind=="released" and a.receipt and a.receipt==b.receipt and a.year==b.year:
				var title = b.get("law","国家解体")+"与居民转归"
				parts.append(_part([a,b],title,"%s，%s%s"%[_year(b.year),b.base,a.base],"同一笔存续结算",100))
			else: continue
			used[a.id] = true
			used[b.id] = true
			break
	for f in rows:
		if used.has(f.id): continue
		var key = []
		if f.kind in FRONTIER: key = ["frontier"]
		elif f.kind in VITALS: key = ["people",f.sid]
		elif f.kind=="invest": key = ["invest",f.stat]
		elif f.has("study"): key = ["study"]
		else:
			parts.append(_single(f))
			continue
		groups.get_or_add(key,[]).append(f)
	for key in groups:
		var group = groups[key]
		match key[0]:
			"frontier": parts.append(_frontier(group))
			"people": parts.append(_people(group))
			"invest": parts.append(_invest(group))
			"study": parts.append(_research(group))
	return parts


static func compose(facts,rule):
	var rows = facts.values()
	rows.sort_custom(_order)
	var foundation = rows.filter(func(f):return f.kind=="founded")
	var parts = _topics(rows.filter(func(f):return f.kind!="founded"))
	for part in parts:
		if part.ids.any(func(id):return facts[id].kind=="fall"): part.weight += 100
		elif part.ids.any(func(id):return facts[id].kind=="famine"): part.weight += 50
		elif part.ids.any(func(id):return Charter.matches(rule,facts[id].kind) or (rule.focus=="学术" and facts[id].has("study"))):
			part.weight += 20
	parts.sort_custom(func(a,b):return a.weight>b.weight if a.weight!=b.weight else a.ids.front()<b.ids.front())
	# 卷首突出一条主线，不把无关的次要史事硬接在末尾。
	var segments = parts.slice(0,1)
	if parts.size()>1:
		var main_rows = parts.front().ids.map(func(id):return facts[id])
		var secondary = parts[1]
		var paired = main_rows.any(func(f):return f.kind in ["discovery","effective"]) and secondary.ids.size()>=3 and secondary.relation=="入卷研究增量"
		var crisis = main_rows.any(func(f):return f.kind=="fall") and secondary.ids.any(func(id):return facts[id].kind=="famine")
		if paired or crisis: segments.append(secondary)
	if foundation:
		var start = foundation.front()
		var intro = _part([start],start.name+"定都","建国时定都"+start.name+"。","建国封页",0)
		if not segments: segments.append(intro)
		else: segments.push_front(intro)
	if not segments: return {}
	var main = parts.front() if parts else segments.front()
	var title = main.title
	var title_refs = main.get("title_refs",main.refs)
	if foundation and main.relation=="异地纪年":
		var last = facts[main.ids.back()]
		if last.kind=="explore" and last.success:
			title = foundation.front().name+"定都，"+last.name+"入图"
			title_refs = [foundation.front().id,last.id]
	return {"title":title,"title_refs":title_refs,"focus":rule.focus,
		"text":"".join(segments.map(func(part):return part.text)),"segments":segments}
