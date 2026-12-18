extends SceneTree
## 在独立演示局封页后，只取本国实录副本。
const Trial = preload("res://game/world/supply_trial.gd")
const C = preload("res://game/history/chronicle.gd")
const CID = "tuomatou"
const R = preload("res://text_core/records/receipts.gd")


func _initialize():
	var w = Trial.create()
	w.step()
	var pages = w.journal.reports.duplicate(true)
	print(OS.get_user_data_dir())
	var draft = []
	for n in [1,2]:
		for e in pages[n][CID]:
			print(C.ref_no(e)," ",e.data.get("summary",C.describe(e))," → ",C.describe(e))
		var item = R.collect(pages[n][CID],false)
		var compared = R.collect(pages[n][CID])
		print("取舍试写 ",compared.text,compared.refs)
		print("试写 ",item.text," 年末在册",item.pop,"人。",item.refs)
		draft.append(C.date(n)+"，"+compared.text)
		for base in [true,false]:
			var a = C.annual(pages,CID,n,base)
			print(a.text," ",a.sources)
		if n==2:
			var article = C.Article.annual(w,CID,n)
			for id in ["tuomatou","leviathan","chong","niciyuan","mingmingming"]:
				var pair = C.Editions.for_reader(id)
				print(pair.name,"　",C.Editions.render(pair,article).text)
	print("试写国史 ","".join(draft))
	for base in [true,false]:
		var v = C.volume(pages,CID,0,2,{},base)
		print(v.text)
		for p in v.passages: print(p.refs)
	quit()
