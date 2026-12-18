extends RefCounted
## 正式史书的只读试读会话。按需逐页编纂，读者换国、换局或倒退年份时丢弃旧缓存。
const Book = preload("compilation.gd")
const Reviews = preload("reviews.gd")
const Again = preload("reappraisal.gd")
const Eras = preload("era_reviews.gd")
const C = Book.Materials.C
var pages = []
var volumes = {}
var _entries = {}
var decisions = {}
var receipts = {}
var country = ""
var limit = -1
var error = ""
var _compiler
var _key = []
var _critic
var _track = {}


func begin(world,cid,cutoff):
	if cid not in world.order or cutoff<0 or cutoff>=world.history.size() or cutoff>=world.journal.pages.size(): return false
	var journal = world.journal
	var founding = journal.pages[0].get(cid,[])
	if not founding: return false
	var end = mini(cutoff,world.history[cutoff].nations[cid].get("fell",cutoff))
	var key = [world.get_instance_id(),journal.world,journal.line,cid]
	if key!=_key or end<limit or error:
		_key = key
		country = cid
		pages.clear()
		_entries.clear()
		decisions.clear()
		receipts.clear()
		volumes.clear()
		_track = {}
		_compiler = Book.new()
		error = ""
		var rules = Book.Charter.defaults(founding.front().civilization)
		if not _compiler.configure(rules): error = "无法读取本国编纂制度。"
	limit = end
	return not error


func finished():
	return error!="" or _compiler.stopped or pages.size()>limit


# 一次只取一年的封页。没有访问 pending 的路径。
func advance(world):
	if finished(): return
	var journal = world.journal
	if _key!=[world.get_instance_id(),journal.world,journal.line,country]:
		error = "时间线已切换，请重新打开史书。"
		return
	var n = pages.size()
	var packet = Book.Materials.project(Book.Materials.collect(world,country,n))
	if not packet:
		error = "第%d年缺少完整封页，试读已暂停。"%n
		return
	var page = _compiler.append_year(packet,journal.branches)
	if not page:
		error = "第%d年的封页与前一年不连续，试读已暂停。"%n
		return
	pages.append(page)
	_track = {}
	for b in page.books.editions: volumes.get_or_add(b.volume,[]).append(b)
	decisions.merge(page.decisions)
	for row in packet.rows.values():
		# 明细编号可能带路径。原战报只接受整单编号，快照不冒充整单。
		receipts[row.id] = row.ref
	for e in journal.pages[n][country]:
		_entries[e.id] = e


func source(id):
	if not decisions.has(id): return {}
	var d = decisions[id]
	var ref = receipts[id]
	var e = _entries.get(ref,{})
	return {"year":d.year,"no":d.no,"text":d.text,"ref":ref,"report":C.ref_no(e) if e else ""}


func chain(volume,version):
	var editions = volumes.get(volume,[])
	if version<1 or version>editions.size(): return []
	return editions.slice(0,version)


func topics(history):
	return Reviews.Topics.build(history,_entries)


func reviews(book,index):
	if not _critic: _critic = Reviews.new()
	return _critic.compare(book,index)


func later(old,branches):
	return Again.read_again(old,pages,_entries,branches)


func eras(old,branches):
	if not _critic or country not in Reviews.READERS: return {}
	if not _track: _track = Eras.Outlook.build(_critic.views.profile(country),pages,_entries,branches)
	return Eras.compare(old,_track,_critic)
