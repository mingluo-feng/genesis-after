extends SceneTree
const Editions = preload("res://text_core/editions.gd")
const Design = preload("res://text_core/voice_design.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")


func _replay(sample):
	var world = Sim.new()
	world.cfg.rules_version = Sim.FRONTIER
	world.use_history_demo_stats()
	var cid = "mingmingming"
	var profile = Design.preset("forum_voice")
	profile.words += "\n翻旧帖→旧帖考古"
	profile.speaker = "发帖人"
	Design.assign(world.races[cid],{"skill":"forum_voice","profile":profile})
	world.start("连山")
	for i in 60: world.step()
	var pages = world.journal.pages
	var base = C.Article.volume(world,cid,0,60)
	assert(base.kind=="国史长篇" and base.text==sample.text)
	# 换译笔会改变开局编号，事件的年号和序号保持一致。
	var local_id = func(id): return id.substr(id.find("/"))
	assert(base.refs.map(local_id)==sample.refs.map(local_id))
	var book = C.volume(pages,cid,0,60)
	assert(book.aligned and book.passages.size()==6)
	assert("旧帖考古" in book.passages[0].text and "发帖人" in book.passages[-1].text)
	for i in book.passages.size():
		assert(book.passages[i].sources==base.passages[i].sources and book.passages[i].refs==base.passages[i].refs)
	return true


func _initialize():
	var rows = JSON.parse_string(FileAccess.get_file_as_string("res://data/history/voice_chapters.json"))
	var collection = []
	for row in rows:
		var trials = {}
		var count = row.titles.size()
		assert(row.text.split("\n\n").size()==count)
		for id in row.refs: assert(row.evidence.has(id))
		for skill in Design.BASE:
			var p = Design.preset(skill)
			assert(not Design.problem(p))
			var pair = Editions.for_reader("",skill).merged({"profile":p})
			var result = Editions.render(pair,row)
			print(row.topic," ",skill," ",result.text if row.kind=="国史" else result.text.left(30))
			assert(result.pen and not result.error and "null" not in result.text and "undefined" not in result.text)
			var parts = Editions.paragraphs(result,count)
			assert(parts.size()==count)
			if row.kind=="国史":
				for i in count:
					for key in [["落麓","星岬","六","8名兽人","南林","落滩"],["星崖","19","21","两"],["24","27","175","49"],["34","松麓","不足一年"],["20","37","十八","长丘","亡故1人"]][i]:
						assert(key in parts[i],skill+" "+key+" "+parts[i])
				for section in row.facts["段落"]:
					for item in section:
						if item.topic=="species": assert(result.text.count(item.text)==1)
			trials[skill] = parts
			p.frame = "试阅　{正文}"
			p.words += "\n白关→错地\n星崖→错地\n175→错数\n亡故→错引"
			var revised = Editions.render(pair,row)
			assert(revised.text.begins_with("试阅"))
			assert(revised.text=="试阅　"+result.text)
		collection.append(trials)
	assert(_replay(rows.back()))
	var f = FileAccess.open("user://chapter_trials.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(collection,"  ",false))
	f.close()
	print("VOICE CHAPTERS PASS ",ProjectSettings.globalize_path("user://chapter_trials.json"))
	quit()
