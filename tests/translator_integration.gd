extends SceneTree
const Sim=preload("res://simulation/core/simulation.gd")
const Records=preload("res://game/history/records.gd")
const GameArticle=preload("res://text_core/game_article.gd")
const Core=preload("res://text_core/engine.gd")
const C=preload("res://game/history/chronicle.gd")
const Editions=preload("res://text_core/editions.gd")
var errors=0
var year_count=0
var volume_count=0

func verify(ok,msg):
	if not ok:
		errors+=1
		push_error(msg)

func check_world(w,pens):
	var pages=w.journal.reports
	var valid={}
	for page in pages:
		for entries in page.values():
			for e in entries: valid[e.id]=e.round
	for cid in w.order:
		var pair=Editions.for_reader(w.races[cid].id)
		var voice=C.national_voice(w,cid,0)
		var report_pair=pair.merged({"dates":{"founding":0,"calendar":voice.calendar}})
		var recent=[]
		var histories=[]
		for tr in pens: histories.append([])
		for n in pages.size():
			var row=GameArticle.annual(w,cid,n)
			var official=C.annual(pages,cid,n,false,voice)
			var expected=Editions.step(report_pair,row,recent)
			verify(official.pen and not expected.error and expected.text==official.text and official.sources==row.refs,"正式导语 "+cid+str(n))
			verify(C.report(w,cid,n).split("\n",true,1)[1].begins_with(expected.text+"\n"),"战报显示译文")
			verify("null" not in official.text and "undefined" not in official.text,"导语字段")
			if cid=="leviathan": verify("胜利纪要" in official.text and "同志" not in official.text,"总统府战报")
			var lines=C.report(w,cid,n,true).split("\n")
			verify(lines[1]==row.text and row.text and "{" not in row.text,"战报导语 "+cid+str(n))
			verify(row.anchor in row.refs and row.refs.all(func(id):return valid.has(id) and valid[id]<=n),"战报出处")
			verify(lines.size()==3+pages[n][cid].size(),"实录条数")
			for i in pages[n][cid].size():
				verify(lines[i+3].begins_with("〔"+C.ref_no(pages[n][cid][i])+"〕"),"实录编号")
			for i in pens.size():
				var result=pens[i].step(row,histories[i])
				verify(not result.error and "null" not in result.text,"缺少题材字段 "+row.topic+" "+pens[i].pen.title+" "+result.text.left(45))
			year_count+=1
		var spans=[[0,0],[1,1],[0,60],[3,41],[60,60]]
		for era in C.chapters(pages,cid,60): spans.append([era.start,era.stop])
		for span in spans:
			var row=GameArticle.volume(w,cid,span[0],span[1])
			var edition=C.volume(pages,cid,span[0],span[1],w.reports[cid].annals)
			var translated=Editions.render(pair,row)
			verify(edition.pen and not translated.error and translated.text==edition.text,"正式国史 "+cid+str(span))
			verify("null" not in edition.text and "undefined" not in edition.text,"国史字段 "+cid+str(span))
			verify(edition.passages.size()==row.passages.size(),"译文段落")
			if row.kind=="国史长篇":
				verify(edition.pen==pair.specific.pen.title and edition.aligned,"不得绕过长篇译笔 "+cid)
			for i in 5:
				var trial=pens[i].translate(row)
				verify(not trial.error and "null" not in trial.text,"跨族国史 "+cid+str(span)+pens[i].pen.title+" "+trial.error)
			var v=C.volume(pages,cid,span[0],span[1],w.reports[cid].annals,true)
			verify(row.text==v.text and row.text and "{" not in row.text and row.kind in ["国史","国史长篇"],"国史正文 "+cid+str(span))
			verify(row.text=="\n\n".join(row.passages.map(func(p):return p.text)),"国史段落")
			verify(row.refs and row.refs.all(func(id):return valid.has(id) and valid[id]<=span[1]),"国史时间边界")
			for i in row.passages.size():
				verify(edition.passages[i].sources==row.passages[i].sources and edition.passages[i].refs==row.passages[i].refs,"正式国史出处")
				verify(row.passages[i].sources==v.passages[i].sources and row.passages[i].refs==v.passages[i].refs,"国史出处")
			volume_count+=1

func _initialize():
	var w=Sim.new()
	w.start_history_demo()
	for n in 20: w.step()
	var cid=w.races.keys()[0]
	var v=GameArticle.volume(w,cid,0,20)
	var a=GameArticle.annual(w,cid,20)
	for n in 40: w.step()
	var before=Records.fingerprint(w)
	var pages=JSON.stringify(w.journal.pages)
	verify(v==GameArticle.volume(w,cid,0,20),"不能读取未来")
	verify(a==GameArticle.annual(w,cid,20),"战报不能读取未来")
	var lib=JSON.parse_string(FileAccess.get_file_as_string("res://data/translators.json"))
	var pens=lib.pens.map(func(s):return Core.new(s))
	check_world(w,pens)
	var modern=Sim.new()
	modern.start("云海")
	for n in 60: modern.step()
	check_world(modern,pens)
	print("shared drafts: ",year_count," annual, ",volume_count," history")
	for k in w.races:
		for src in lib.blind:
			var article=GameArticle.volume(w,k,0,60)
			var actual=GameArticle.translate(w,k,0,60,src)
			var lab=Core.new(src).translate(article,[],true)
			verify(not actual.error and actual.text==lab.text and actual.refs==article.refs,"共用实录和译笔 "+k)
	verify(before==Records.fingerprint(w) and pages==JSON.stringify(w.journal.pages),"试读改变了世界")
	var pen=Core.new("// @name 测试\n// @option 称呼=本国\nfunction translate(a,p) { return p.称呼 + a.text }")
	pen.params["称呼"]="故乡"
	pen.pen.profile={"Words":"故乡→霜原\n霜原→重复替换"}
	var loaded=Core.new(pen.export_source())
	verify(loaded.translate(v).text.begins_with("霜原"),"保存参数和词表")
	var sample={"text":"存粮从4份增加到6份。","year":1,"country":"测试","world":"模拟"}
	var broken=Core.new("function translate(){return 1/0}")
	var backup=Core.new('// @name 通用\nfunction translate(a){return "通用"+a.text}')
	verify(Editions.render({"specific":broken,"general":backup},v).text=="通用"+v.text,"通用译笔回退")
	verify(Editions.render({"specific":broken,"general":broken},a).text==a.text,"双重出错返回底稿")
	for src in ["function translate(a){ return a.facts }","function translate(a){ return OS.execute('test') }","function translate(){return translate()}","function translate(){return 'a'.repeat(500000)}","function translate(){return (","function translate() {return 1/0}"]:
		var r=Core.new(src).translate(sample,[],true)
		verify(r.error!="" and r.text==sample.text and r.original,"无效译笔应回退 "+src)
	var memory=Core.new("function translate(a,p,m,api){const n=(m.get('n')||0)+1; m.set('n',n); return ''+n}")
	var recent=[]
	for i in 10:
		verify(memory.step(sample,recent,3,true).text==str(i+1) and recent.size()<=3,"短期记忆")
	print("translator integration failures ",errors)
	quit(errors)
