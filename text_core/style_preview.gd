extends RefCounted
## 编辑器的示例只构造一件假设事件。正文、种族保留句和观测格式沿用游戏接口。
const Editions = preload("res://text_core/editions.gd")
const Entities = preload("res://text_core/records/entity_story.gd")
const Packs = Editions.Packs
const CASES = [
	["添丁","growth","settlement",["birth","growth"],"年内添了1人，至岁末共有12人。"],
	["探路折损","scout_loss","explore",["explore","scout_loss","loss"],"外出探路折损1人。至岁末，在册12人。"],
	["取得新地","claim","expand",["claim"],"本年取得青谷，派去1人，年末在册12人。"]
]


static func species_styles(mix,profiles):
	var result = {}
	for sid in mix:
		var profile = profiles[sid]
		var skills = {}
		for id in Packs.Species.Composition.skills(profile):
			var item = Packs.Species.resolve(profile,id)
			if item.effect=="narrative": skills[id] = item
		result[sid] = skills
	return result


static func annual(pack,profiles,styles,index):
	var sample = CASES[index]
	var e = {"id":"example","round":1,"kind":sample[2],"data":{"region":"青谷","success":index==2},
		"source":"","evidence":{"inputs":{},"narrators":{}}}
	# 为本例指定一个实际在名单中的族群，只让它参与这次事件。
	var matches = e.evidence.narrators
	for sid in styles:
		for id in styles[sid]:
			var item = styles[sid][id]
			for topic in sample[3]:
				if topic not in item.topics: continue
				matches[id] = {"id":id,"species":sid,"name":profiles[sid].name,"title":item.name,
					"topic":topic,"place":"月渡","count":1}
				break
		if matches: break
	var facts = {"史事":sample[1],"人数":12,"新生":int(index==0),"暂余":12-int(index==0),
		"损失":int(index==1),"当年":1,"地点":"青谷","新地":"青谷" if index==2 else "",
		"派出":int(index==2),"连续年数":0,"初数":12+int(index==1)-int(index==0)}
	var row = {"country":pack.name if pack.name else "本国","home":"月渡","world":"示例",
		"id":-3,"kind":"年报","topic":sample[0],"text":sample[4],"year":1,"first":1,
		"anchor":e.id,"refs":[e.id],"facts":facts}
	var pair = Editions.for_reader(pack.id,pack.get("national_pen",""))
	if pair and pack.has("pen_profile"):
		pair = pair.merged({"profile":pack.pen_profile})
		var pattern = ["年内添了{新生}人，至岁末共有{人数}人。","外出探路折损{损失}人。至岁末，在册{人数}人。","本年取得{新地}，派去{派出}人，年末在册{人数}人。"][index]
		facts["句式"] = {"pattern":pattern,"values":facts.duplicate()}
	row.manuscript = Editions.Writing.Manuscript.start(row,{e.id:e})
	return Editions.render(pair,row).text


static func observation(rules):
	var skill = Packs.Behavior.entity_trait({"country":rules})
	var route = ["月渡","青谷"] if skill.get("entity",{}).get("motion")=="wind" else ["月渡"]
	var d = {"entity":skill.get("name",""),"deposit":rules.get("deposit",{}).get("name",""),
		"focus":"entity_narrative" in rules.traits,"objective":"objective_record" in rules.traits,
		"own":true,"year":1,"visits":{},"losses":[],"people":[],"converted":0,"contacts":[],
		"collection":"","units":3,"waters":[],"coverage":{},"births":[],"routes":[]}
	if skill:
		if rules.has("birth"): d.births.append({"place":"月渡","day":1})
		for t in route: d.visits[t] = 2+route.find(t)
		d.routes.append({"day":2,"end":3,"via":route,"done":true,"continued":false})
	if d.deposit: d.coverage["月渡"] = {"units":3,"density":300}
	return Entities.observation([d],true)
