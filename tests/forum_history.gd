extends "res://tests/workshop.gd"
## 用随附世界的实际分篇检查回帖正文、族录引文和逐段出处。
const C = preload("res://game/history/chronicle.gd")


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(_select("world","无名之地") and await _ready_map())
	preload("res://tests/roster.gd").select_settled(panel)
	assert(await _ready_map())
	var w = panel.new_world()
	for i in 36: w.step()
	var cid = "niciyuan"
	var stamp = Records.fingerprint(w)
	var pages = w.journal.reports
	var voice = C.national_voice(w,cid,36)
	var draft = C.volume(pages,cid,19,36,voice,true)
	var v = C.volume(pages,cid,19,36,voice)
	assert(v.aligned and v.pen=="二刺螈仌 · 版聊")
	var topics = []
	for i in draft.passages.size():
		var reply = v.passages[i]
		assert(reply.refs==draft.passages[i].refs and reply.sources==draft.passages[i].sources)
		for item in draft.passages[i].items:
			topics.append(item.topic)
			var line = reply.text
			assert(item.text not in line and "null" not in line)
			match item.topic:
				"retry":
					assert(item.fields.region in line and item.fields.times+"次" in line)
					assert("第19年" in line and "第21年" in line and "楼主回复" in line)
				"retreat":
					assert(item.fields.region in line and item.fields.reason in line and "楼主回复" in line)
				"pause":
					assert("第20年" in line and "第37年" in line and item.fields.years+"年" in line and "进度条" in line)
				"reserve": assert(item.fields.before in line and item.fields.left in line)
	for topic in ["retry","retreat","pause","reserve"]: assert(topic in topics)
	# 未登记的新题材也能按句式写成回复。地名恰好包含词表里的“年末”，必须原样显示。
	var copy = draft.duplicate(true)
	for part in copy.passages:
		for item in part.items:
			if item.topic in ["retry","retreat","pause","transition"]: item.topic = "unknown"
	var pair = C.Editions.for_country(pages,cid).merged({"dates":C._dates(voice)})
	var row = C.Article.from_volume(pages,cid,w.races[cid].name,copy)
	assert(C.Editions.render(pair,row).text==v.text)
	var phrase = {"topic":"unknown","first":1,"year":1,"region":"年末湾","text":"元年，因雨季，渡船停靠年末湾。"}
	C.Article._phrasing(phrase,{"pattern":"{at}，因{reason}，渡船停靠{region}。","text":phrase.text},
		{"at":"元年","reason":"雨季","region":"年末湾"})
	var test = pair.specific.translate({"kind":"国史","text":phrase.text,"facts":{"段落":[[phrase],[phrase]]}})
	assert(not test.error and "楼主回复" in test.text and test.text.count("渡船停靠年末湾")==2 and "雨季" in test.text)
	assert(v.species_lines.size()==2)
	for quote in v.species_lines:
		assert(v.text.count(quote.text)==1 and quote.text in v.passages[quote.section].text)
		if quote.trait=="hidden_roll": assert("别追问是谁" in quote.text)
	screen._install(w,0,cid)
	screen._open_book()
	screen.book.show_era(19)
	assert(screen.book.source_volume.text==v.text)
	await _shot("forum-history")
	assert(Records.fingerprint(w)==stamp)
	print("FORUM HISTORY PASS\n",v.text)
	quit()
