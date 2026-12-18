extends SceneTree
## 用种子重新模拟，档案只作期望值。防止游戏和测试台同时退回通用译笔却仍然通过对照。
const Sim = preload("res://simulation/core/simulation.gd")
const Article = preload("res://text_core/game_article.gd")
const Editions = preload("res://text_core/editions.gd")
const C = preload("res://game/history/chronicle.gd")
var errors = 0
var volumes = 0
var identical = 0
var corrected = 0


func verify(ok,msg):
	if not ok:
		errors+=1
		push_error(msg)


func _check(w,cid,card):
	var live = Article.volume(w,cid,0,60)
	var label = card.world+"/"+card.home
	verify(live.kind==card.kind and live.topic==card.topic and live.text==card.text,label+" 底稿")
	var official = C.volume(w.journal.pages,cid,0,60)
	verify(official.get("aligned",false) and official.passages.size()==6,label+" 查证段落")
	for key in w.order:
		var pair = Editions.for_reader(key)
		var expected = pair.specific.translate(card).text
		var actual = Editions.render(pair,live)
		if key=="mingmingming" and card.facts["终派"]<60:
			# 旧稿的合照写死了“第60年出发”，只允许改动这一个时间说明。
			var place = card.facts["终地"]
			expected = expected.replace("去"+place+"的也出发了，","最后一次送人出去，是第%d年去%s。"%[card.facts["终派"],place])
			corrected+=1
		else: identical+=1
		verify(not actual.error and actual.pen==pair.specific.pen.title and actual.text==expected,label+" "+key)
		var profile = Editions.Packs.Design.preset(pair.skill)
		profile.frame = "试阅　{正文}"
		var revised = Editions.render(pair.merged({"profile":profile}),live)
		verify(revised.text=="试阅　"+expected and Editions.paragraphs(revised,6).size()==6,label+" 长篇试稿 "+key)
		if cid==key: verify(official.text==expected,label+" 正式稿")
	volumes+=1


func _white_pass(w,cards):
	var cid = "mingmingming"
	var part = Article.volume(w,cid,14,17)
	var reference = cards.filter(func(c): return c.world=="连山" and c.home=="白关" and c.topic=="增地未增口").front()
	verify(part.text==reference.text and part.topic==reference.topic,"白关分篇")
	var short = Article.volume(w,cid,0,17)
	verify(short.kind=="国史长篇" and not short.facts.has("复研") and not short.facts["复地"],"不得预告复研与旧地")
	for id in w.order:
		var pair = Editions.for_reader(id)
		var r = Editions.render(pair,short)
		verify(r.pen==pair.specific.pen.title and "null" not in r.text and "60年" not in r.text and "六十年" not in r.text,"短卷 "+id)
	var old = cards.filter(func(c): return c.world=="连山" and c.home=="白关" and c.kind=="年报" and c.year>=14 and c.year<=17)
	var past = []
	for year in range(14,18):
		var row = Article.annual(w,cid,year)
		verify(row.text==old[year-14].text and row.topic==old[year-14].topic,"白关战报 "+str(year))
		var recall = Editions.step(Editions.for_reader("chong"),row,past)
		if year==17: verify("从星原到灵湾" in recall.text,"连续外派的回忆应接上第一年")


func _initialize():
	var cards = JSON.parse_string(FileAccess.get_file_as_string("res://labs/translator/samples/archive.json")).cards
	var worlds = {}
	for card in cards:
		if card.kind!="国史长篇": continue
		if not worlds.has(card.world): worlds[card.world]=[]
		worlds[card.world].append(card)
	for key in worlds:
		var w = Sim.new()
		# 固定样稿采自有边地撤守、尚无灭国和文化减免的版本。
		w.cfg.rules_version = Sim.FRONTIER
		# 同期五国的开局属性也须随样稿还原，否则模拟会在撰写底稿前就偏离。
		w.use_history_demo_stats()
		w.start(key)
		for n in 60: w.step()
		for card in worlds[key]:
			var ids = w.order.filter(func(cid): return w.journal.pages[0][cid][0].data.region==card.home)
			verify(ids.size()==1,"初地 "+card.home)
			if ids.size()==1: _check(w,ids.front(),card)
		if key=="连山": _white_pass(w,cards)
	verify(volumes==47 and identical==210 and corrected==25,"长篇覆盖")
	print("calibration ",worlds.size()," worlds, ",volumes," volumes, ",identical," exact, ",corrected," dates corrected, errors ",errors)
	quit(errors)
