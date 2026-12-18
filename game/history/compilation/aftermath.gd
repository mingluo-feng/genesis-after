extends RefCounted
## 一条旧评的后续证据。读本国封页，不限于后来被选作卷首的事件。
## pages 由逐年编纂提供，最后一页就是重评的截止年。entries 可能含未来，禁止遍历。
const Book = preload("compilation.gd")
const Manuscript = Book.Materials.Manuscript
const KINDS = ["claim","lost","survey","attempt","retreat","discovery"]


static func _receipt(d,ctx,entries):
	var e = entries.get(d.id,{})
	if not e or e.id!=d.id or e.kind!=d.kind or e.world!=ctx.world or e.country!=ctx.country: return {}
	if e.round!=ctx.year or e.branch!=ctx.branch or e.evidence.version!=ctx.rules: return {}
	if d.id!="%s/%d/%d"%[e.branch,e.round,e.seq]: return {}
	return e


static func _note(s,e,kind,text,brief=""):
	s.events.append({"year":e.round,"id":e.id,"kind":kind,"text":text,"brief":brief if brief else text.trim_suffix("。")})


static func _site(s,e,key):
	var local = e.evidence.inputs.get("local",{})
	var row = local.get("sites",{}).get(key,{})
	if not local.has("routes") or not row or not row.has_all(["harvest","consumed","short","after"]): return
	var delivered = 0
	for r in local.routes:
		if r.kind=="food_transfer" and r.from==key and r.to!=key: delivered += r.count
	var pop = 0
	for count in row.after.values(): pop += count
	s.harvest += row.harvest
	s.consumed += row.consumed
	s.delivered += delivered
	s.shortage += row.short
	s.population = pop
	s.samples += 1
	var text = "收粮%d，食用%d，缺粮%d，外调送达%d，年末%d人。"%[row.harvest,row.consumed,row.short,delivered,pop]
	_note(s,e,"site",text)


static func _follow(s,e,key,topic):
	if topic.kind=="discovery":
		if e.kind=="effective" and e.get("source")==topic.id and not s.applied:
			s.applied = e.round
			_note(s,e,"applied","这项改良开始施行。")
		return
	var place = topic.details.place
	if e.kind=="fall":
		_note(s,e,"fall","国家解体，追查至此为止。","国家解体")
		s.fall = e.round
		return
	# 再得同地是另一笔拓地。旧账永远停在第一次撤出或发现另一次取得时。
	if s.returned: return
	if e.kind=="settlement":
		if s.gained and not s.left: _site(s,e,key)
		return
	if e.data.get("region")!=key: return
	if e.kind=="retreat" and s.gained and not s.left:
		s.left = e.round
		var reason = e.data.get("reason","")
		_note(s,e,"left","撤出%s。"%place+("原件记「%s」。"%reason if reason else ""),"撤出"+place)
	elif e.kind=="expand" and e.data.success:
		if s.left or s.gained:
			s.returned = e.round
			_note(s,e,"returned","再次取得%s，另记新账。"%place,"再得"+place)
		else:
			s.gained = e.round
			_note(s,e,"gained","取得%s。"%place)


static func trace(old,pages,entries,branches={}):
	if not old or not pages or old.topic.kind not in KINDS: return {}
	var topic = old.topic
	var prior = {}
	var published = false
	var anchor = {}
	var key = ""
	var s = {"events":[],"gained":0,"left":0,"returned":0,"applied":0,"fall":0,
		"harvest":0,"consumed":0,"shortage":0,"delivered":0,"population":0,"samples":0}
	for page in pages:
		var ctx = page.context
		if ctx.country!=old.country or (prior and not Book.continues(prior,ctx,branches)): return {}
		prior = ctx
		if page.decisions.has(topic.id):
			anchor = _receipt(page.decisions[topic.id],ctx,entries)
			if not anchor: return {}
			key = anchor.data.get("region","")
			if topic.kind!="discovery" and not key: return {}
			if topic.kind=="claim": s.gained = ctx.year
			if topic.kind=="retreat": s.left = ctx.year
		if ctx.year==old.year:
			published = page.books.editions.any(func(b):return b.id==old.edition and b.context==ctx)
			if not published or not anchor: return {}
		if not anchor: continue
		# 草稿到印本之间若已有结局，不把早已发生的变化充作后来的新证据。
		var events = []
		for d in page.decisions.values():
			if d.kind not in ["expand","retreat","settlement","effective","fall"]: continue
			var e = _receipt(d,ctx,entries)
			if not e: return {}
			if e.round==anchor.round and e.seq<=anchor.seq: continue
			if ctx.year<=old.year and e.kind=="settlement": continue
			events.append(e)
		events.sort_custom(func(a,b):return a.seq<b.seq)
		for e in events: _follow(s,e,key,topic)
		if ctx.year<=old.year and s.events: return {}
		if page.stopped and ctx.year!=pages.back().context.year: return {}
	if not published: return {}
	s.as_of = prior.year
	s.branch = prior.branch
	s.place = key
	return Manuscript.lock(s)
