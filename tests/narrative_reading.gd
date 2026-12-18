extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Writer = preload("res://game/history/annual_report.gd")
const Records = preload("res://game/history/records.gd")
const Library = preload("res://game/narrative/narrative_pack.gd")
const GROUPS = [
	["chong",1,["niciyuan","tuomatou","mingmingming","chong","leviathan"]],
	["tuomatou",19,["chong","mingmingming","leviathan","niciyuan","tuomatou"]],
	["niciyuan",23,["mingmingming","leviathan","tuomatou","chong","niciyuan"]],
	["mingmingming",7,["leviathan","chong","niciyuan","tuomatou","mingmingming"]]]
var blind = ["# 把国名遮住以后","","四轮，每轮五国的战报文风各出现一次，顺序会变。每轮读的是同一国同一年的封页。这里摘录战报导语，不显示报头、史评或编号。","","试着把每段话分给托码头、利维坦联合众国、牛牛冲族、二刺螈仌、名名名。可以留空。也请记下让你做出判断的词和你觉得重复的句子。"]
var key = ["# 试读答案与取材","","先读[匿名稿](五国匿名试读.md)。以下是观察者用五种文风重述同一段历史的阅读实验，供比较各国选材与用语。编号只对应原始事件。"]
var comparison = ["# 五国六十年国史对照","","以地区世界 industry-0 的同一批封页生成两版全卷。编号可在游戏内回查。每国另选一份战报，保留题头、史评和逐笔实录。"]
var writer = Writer.new()


func _blind(w):
	var pages = w.journal.pages
	for i in GROUPS.size():
		var cid = GROUPS[i][0]
		var n = GROUPS[i][1]
		var order = GROUPS[i][2]
		var label = "## 第"+str(i+1)+"轮"
		blind.append("\n"+label)
		key.append("\n"+label+" · "+w.races[cid].name+" · 第"+str(n)+"年")
		key.append("\n"+C.full_report(w,cid,n).replace("\n","\n\n"))
		var seen = {}
		for j in order.size():
			var id = order[j]
			var lead = writer.compose(pages,cid,n,id)
			var text = lead.text
			assert(not text.contains("{") and lead.reader == id)
			var refs = []
			var proof = lead.memory.sources if lead.memory.get("in_lead") else lead.sources
			for source in proof:
				assert(int(source.split("/")[1]) <= n)
				refs.append("〔%d.%02d〕" % [int(source.split("/")[1]),int(source.split("/")[2])])
			var sign = "甲乙丙丁戊"[j]
			blind.append("\n**"+sign+"**　"+text)
			key.append("\n"+sign+"　"+w.races[id].name+"　"+lead.key+"　"+"".join(refs))
			seen[text] = true
			print(i+1," ",id," ",lead.key," ",text)
		assert(seen.size() == 5)
	return true


func _compare(w):
	var pages = w.journal.pages
	var numbers = 0
	var muted = 0
	var uniform = 0
	var first = {"chong":1,"tuomatou":19,"mingmingming":7,"leviathan":4,"niciyuan":23}
	for cid in w.order:
		var voice = w.reports[cid].annals
		var v = C.volume(pages,cid,0,60,voice)
		var original = C.original_text(v,pages,cid,voice)
		var n = first[cid]
		comparison.append_array(["","## "+w.races[cid].name,"","### 旧版国史","",original,"","### "+v.title,"",v.text,
			"","### 同年战报 · 旧版","",C.full_report(w,cid,n).replace("\n","\n\n"),
			"","### 同年战报 · 新版","",C.report(w,cid,n).replace("\n","\n\n")])
		var previous = ""
		for y in range(1,61):
			var row = C.annual(pages,cid,y)
			numbers += pages[y][cid].size()
			if row.key == "silent": muted += 1
			elif row.text == previous: uniform += 1
			previous = row.text
	print("Annual events ",numbers," silent ",muted," adjacent repeats outside silence ",uniform)
	assert(numbers == 867 and muted == 56 and uniform == 0)
	return true


func _init():
	assert(not Library.installed())
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var before = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	assert(_blind(w) and _compare(w))
	assert(Records.fingerprint(w) == before and pages == JSON.stringify(w.journal.pages))
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var folder = args[args.find("--capture")+1]
		var files = {"blind.md":blind,"answers.md":key,"compare.md":comparison}
		for name in files:
			var file = FileAccess.open(folder.path_join(name),FileAccess.WRITE)
			file.store_line("\n".join(files[name]))
			file.close()
	print("NARRATIVE READING PASS")
	quit()
