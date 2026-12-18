extends RefCounted
## 这里只把正式游戏的底稿封装成译笔输入。国史和战报均由 Chronicle 编写。
const Chronicle=preload("res://game/history/chronicle.gd")
const Core=preload("res://text_core/engine.gd")
const Manuscript=preload("res://text_core/records/manuscript.gd")
static var placeholder=RegEx.create_from_string(r"\{(\w+)\}")

# 译笔可先改句式、再填原值。只交出这句实际引用的字段，合段增加的前后文原样保留。
static func _phrasing(scene,item,fields):
	var pattern=item.get("pattern","")
	if not pattern: return
	var values={}
	for match_ in placeholder.search_all(pattern):
		var key=match_.get_string(1)
		if not fields.has(key) or fields[key] is Array or fields[key] is Dictionary: return
		values[key]=str(fields[key])
	var line=pattern.format(values)
	var start=item.text.find(line)
	if not line or start<0: return
	scene.phrase={"pattern":pattern,"values":values,"span":item.get("full_period",false),"prefix":item.text.left(start),
		"suffix":item.text.substr(start+line.length())}

static func _row(pages,cid,country,v,kind,topic,text,refs):
	var home=pages[0][cid][0]
	return {"id":-1,"world":home.id.get_slice("/",0),"country":country,"home":home.data.region,
		"first":v.start,"year":v.stop,"kind":kind,"topic":topic,"text":text,"refs":refs,
		"facts":{"起年":v.start,"初地":home.data.region,"初人":v.opening.after.pop,"终人":v.closing.after.pop,
			"新生":v.born,"派出":v.settlers,"原辖":v.opening.land,"今辖":v.closing.land,
			"折损":v.scouting,"撤次":v.retreats,"饥荒减员":v.famine}}

static func volume(world,cid,first,last):
	if cid not in world.order: return _entity(world,cid,first,last,false)
	var v=Chronicle.volume(world.journal.reports,cid,first,last,{},true)
	return from_volume(world.journal.reports,cid,world.races[cid].name,v)

static func from_volume(pages,cid,country,v):
	var refs=[]
	var passages=[]
	for p in v.passages:
		for id in p.sources:
			if id not in refs: refs.append(id)
		passages.append({"text":p.text,"refs":p.refs,"sources":p.sources})
	var long_form=v.form=="国史长篇"
	var row=_row(pages,cid,country,v,"国史长篇" if long_form else "国史",v.title,v.text,refs)
	if v.has("facts"): row.facts.merge(v.facts,true)
	else:
		row.facts["史事"]="chapter"
		# 供译笔重组分篇。查证编号由传稿单独保存。
		var sections=[]
		for part in v.passages:
			var items=[]
			for item in part.items:
				var fields=item.get("fields",{})
				if item.topic=="receipts":
					row.facts["回执"]=true
					if fields.gain: row.facts["成果"]=true
				var scene={"topic":item.topic,"first":item.first,"year":item.year,"text":item.text}
				_phrasing(scene,item,fields)
				for key in ["pop","region","target","years","lost","share","times","people","before","left","level","name","balanced","fed"]:
					if fields.has(key): scene[key]=fields[key]
				if item.has("began"): scene["began"]=item.began
				items.append(scene)
			sections.append(items)
		row.facts["段落"]=sections
	row.passages=passages
	if v.has("receipt_dates"): row.receipt_dates=v.receipt_dates
	if v.has("entity_story"): row.entity_story=v.entity_story
	return Manuscript.attach(row,pages,cid)

static func annual(world,cid,year):
	if cid not in world.order: return _entity(world,cid,year,year,true)
	var pages=world.journal.reports
	var lead=Chronicle.annual(pages,cid,year,true)
	if not lead: return {}
	return from_annual(pages,cid,world.races[cid].name,year,lead)

static func from_annual(pages,cid,country,year,lead):
	var stats=Chronicle.statistics(pages,cid,year,year)
	var row=_row(pages,cid,country,stats,"年报",lead.get("topic",lead.label),lead.text,lead.sources)
	row.id=-2-year
	row.anchor=lead.anchor
	var f=row.facts
	if lead.has("phrase"): f["句式"]=lead.phrase.duplicate(true)
	f["史事"]=lead.key
	f["连续年数"]=lead.get("duration",0)
	f.merge(lead.get("facts",{}),true)
	f["当年"]=year
	f["人数"]=f["终人"]
	f["暂余"]=f["人数"]-f["新生"]
	if lead.has("entity_story"): row.entity_story=lead.entity_story
	return Manuscript.attach(row,pages,cid)

static func _entity(w,cid,first,last,is_year):
	var pages=Chronicle.Entities.pages_for(w,cid)
	var v=Chronicle.Entities.standalone(pages,cid,first,last,is_year)
	var row={"id":-2-last if is_year else -1,"kind":"年报" if is_year else "国史","topic":v.label if is_year else v.title,
		"country":Chronicle.Entities.name(w,cid),"home":pages[0][cid][0].data.region,"world":w.journal.world,
		"first":first,"year":last,"text":v.text,"refs":v.sources,"observation":true,"tags":v.tags,
		"facts":{"史事":"entity","起年":first,"当年":last,"实体":true}}
	if is_year: row.anchor=v.anchor
	else: row.passages=v.passages
	return row

static func translate(world,cid,first,last,source,blind=true,recent=[]):
	return Core.new(source).translate(volume(world,cid,first,last),recent,blind)
