extends RefCounted
## 同国异代。只把当时看重什么交给撰评者，经历原件不作为旧题的论据。
const Outlook = preload("outlook.gd")
const Manuscript = Outlook.Source.Manuscript
const LENSES = {
	"yield":["生计待考","口粮能否接济得上，才是这笔得失的分寸。"],
	"burden":["先记承担者","总数里若看不见个人的代价，褒贬就下得太早。"],
	"bond":["还须问延续","能让后来人接着过下去的，才是我肯记的功。"],
	"choice":["取舍待考","先查当时还有哪条路可走，再论当事人的过失。"],
	"credit":["功劳须有出处","卷中只记到哪一步，功劳就只能认到哪一步。"],
	"craft":["实效待查","要看经手的人究竟用上了什么，才好评成效。"],
	"ranks":["须逐一核名","先把参与者的去向一一记清，再说这回算不算圆满。"]}


static func _land(d,axis):
	match axis:
		"bond":
			if d.has("settlers"):
				return ["迁居值得记功","我愿把这一页题作「%s初居」。%d人把家迁去，旧乡的日子就有了下文。"%[d.place,d.settlers]]
			return ["地有了，根未明","%s归入版图，旧地与新地能否彼此接续，卷中还看不出来。"%d.place]
		"yield":
			if d.has("food") and d.has("settlers"):
				return ["得地不足贺","拓地用了%s粮，旧卷记得清楚。迁去的%d人靠什么过冬？这一笔不清，且慢贺功。"%[d.food,d.settlers]]
			return ["先查口粮","要论取得%s值不值，得先知道这块地能养活多少人。"%d.place]
		"burden":
			if d.has("loss") and d.has("settlers"):
				return ["得地不能抵折损","为%d人找到落脚处，是功。要拿这些人的好处抵探路者的折损，这笔账我不认。"%d.settlers]
			if d.has("loss"): return ["亏欠仍在","%s可以归众人，探路时付的代价却没能分给众人。"%d.place]
			return ["得地未必同享","%s写进公册，不能就算人人都分得了一份。"%d.place]
		"choice":
			if d.has("settlers"): return ["要听迁居者的意思","%d人迁往%s。名单能证明人去了，不能证明这条路是他们自己选的。"%[d.settlers,d.place]]
			return ["取舍有待追问","为什么一定要取%s？还有哪些地方可选？读到这里，我暂不评功。"%d.place]
		"ranks":
			if d.has("loss"): return ["名册有缺","%s添进了地册，探路的人却从名册里少了。此功须记作有缺。"%d.place]
			return ["抵达有功","能抵达%s，值得一记。能否在此站稳，还须另证。"%d.place]
		"credit":
			if d.tries>1: return ["前人亦有一席","%s得地，前几趟虽未成，也该各占一行。"%d.place]
			return ["得地有据","%s入册的日期有据，首倡之功却不能凭日期独断。"%d.place]
		"craft":
			if d.tries>1: return ["得地未必得法","前几次没办成，后来办成了。两次做法差在哪里？不写清，就还教不了后来人。"]
			return ["尚难仿效","%s得地可记。若要后人照办，仅这一笔还缺做法。"%d.place]
	return []


static func _words(topic,original,axis,question,returning):
	if axis==original.axis and not returning: return [original.verdict,original.text]
	if topic.kind=="claim":
		var land = _land(topic.details,axis)
		if land: return land
	var lens = LENSES.get(axis,["暂存原评","仍须查证。"])
	if topic.kind=="vital":
		var people = topic.details.people
		if axis=="yield": return ["人口须与口粮同读","%s的名册读完，还得把粮册翻开。仅凭人数，我不肯断兴衰。"%people]
		if axis=="burden": return ["逐人记取","%s的每一笔都是一家的事，合成一句国运盛衰，反倒看不见人。"%people]
		if axis=="bond" and not topic.details.losses: return ["可喜的延续","%s有新生，便有了接着写下去的人。这一笔值得贺。"%people]
	if topic.kind in ["lost","survey","attempt"]:
		if axis=="yield": return ["先算这一趟的本钱","往%s去一趟，留下的还够不够再去一趟？凭这页还不能说值。"%topic.details.place]
		if axis=="burden" and topic.details.has("loss"):
			return ["探路者当居首行","探往%s，折损%s。记这一趟，我要把承担代价的人写在地名之前。"%[topic.details.place,topic.details.loss]]
	if topic.kind in ["discovery","effective","adoption","study","invest"] and axis=="craft":
		if topic.kind in ["effective","adoption"]: return ["可记实用之功","卷中已经写到施行。这项功劳可以认，收成要另查。"]
		return ["进益可记","见到进展，值得一记。要说已经用上，还须施行的记录。"]
	return [lens[0],"「%s」一节，%s%s"%[topic.label,question,lens[1]]]


static func _reason(track,state):
	var parts = []
	for kind in state.counts:
		var rule = Outlook.EVENTS[kind]
		if rule[0]!=state.axis: continue
		var count = state.counts[kind]
		if kind=="withdraw": parts.append("有%d年撤出领地，且当年末存粮少于在册人数"%count)
		else: parts.append("%s共见于%d个年份"%[rule[2],count])
	if parts:
		var since = maxi(track.first,state.year-track.window+1)
		var period = "建国" if since==0 else "第%d年"%since
		if since!=state.year: period += "至第%d年"%state.year
		return period+"，"+"，".join(parts)
	if state.previous!=state.axis: return "旧经历淡出，原有偏好重新居首"
	return "沿用原有偏好"


static func compare(old,track,critic):
	if not track or not old or old.country!=track.country or track.editions.get(old.edition)!=old.year: return {}
	var author = old.voices.filter(func(v):return v.id==old.country)
	if not author: return {}
	var original = author.front()
	var profile = critic.views.profile(old.country)
	if profile.weights!=track.base: return {}
	var eras = []
	var seen = {}
	for state in track.years:
		if state.year<old.year: continue
		if eras and state.axis==state.previous: continue
		var axis = state.axis
		var question = profile.motifs[axis][1]
		var pair = _words(old.topic,original,axis,question,seen.has(axis))
		seen[axis] = true
		eras.append({"year":state.year,"axis":axis,"label":critic.axes[axis],"question":question,
			"verdict":pair[0],"text":pair[1],"reason":_reason(track,state),"refs":old.topic.refs.duplicate()})
	if not eras: return {}
	return Manuscript.lock({"schema":"era-reviews-1","edition":old.edition,"country":old.country,"name":original.name,
		"year":old.year,"as_of":track.as_of,"topic":old.topic.id,"eras":eras,"track":track})
