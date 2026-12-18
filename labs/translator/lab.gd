extends "res://labs/translator/widgets.gd"
const Core=preload("res://text_core/engine.gd")
const Style=preload("res://text_core/style.gd")
const Learn=preload("res://text_core/learning.gd")
const Adapter=preload("res://text_core/game_article.gd")
const Editions=preload("res://text_core/editions.gd")
const Sim=preload("res://simulation/core/simulation.gd")
const RecordWorkspace=preload("res://labs/translator/records/workspace.gd")
const Experiment=preload("res://labs/translator/records/experiment.gd")
const Overview=preload("res://labs/translator/overview.gd")
const Entities=preload("res://text_core/records/entity_story.gd")
const ENTITY_MAP="实体试验"
const RecordSamples = preload("res://labs/translator/records/benchmark/source.gd")
const FOREST_MAP = "林歌分摊"
const FAITH_MAP = "合流解体"
const KINDS=["国史长篇","国史","年报","新题材"]
const ROOT="user://translator_lab"
const EMPTY="// @name 新种族\nfunction translate(article, params, memory, api) {\n  return article.text\n}"
const CAPTIONS={"Base":"基础文风","Person":"叙述人称","Bias":"叙述倾向","Focus":"关注重点","Special":"特殊表达"}
var cards=[]
var groups={}
var originals={}
var presets=[]
var generic=[]
var files=[]
var voice=1
var hidden_fields=false
var depth=Editions.MEMORY
var current
var page
var tab="预览"
var stage=1
var overview
var trial
var study
var focus_event=""
var live_settings={}
var draft
var draft_id=-1
var editor
var preview
var status
var profile={}
var race_name
var source_box
var revision=0
var demo_world
var worlds=["史书示例"]
var scenario=1
var demo_id="mingmingming"
var demo_first=0
var demo_last=60
var demo_annual=false
var yearly={}
var records
var layer_view=false
var group_view=-1
var compiling=false
var charters={}

func _ready():
	get_window().title="文风研究台  ·  创世纪"
	get_window().min_size=Vector2i(980,640)
	page=setup()
	var lib=JSON.parse_string(FileAccess.get_file_as_string("res://data/translators.json"))
	for s in lib.pens: presets.append(Core.new(s))
	for s in lib.blind: generic.append(Core.new(s))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	for path in DirAccess.get_files_at(ROOT):
		if path.ends_with(".pen"):
			var pen=read_pen(ROOT.path_join(path))
			if not pen.error and pen.pen.title:
				files.append(ROOT.path_join(path))
				presets.append(pen)
	if "--record-lab" in OS.get_cmdline_user_args(): tab="记录"
	simulate()

func load_samples():
	if cards: return true
	var path="res://labs/translator/samples/archive.json"
	if not FileAccess.file_exists(path): return false
	var archive=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not archive is Dictionary or not archive.get("cards") is Array or archive.cards.size()<=5170: return false
	cards=archive.cards
	originals=archive.get("originals",{})
	for c in cards:
		var key=group_key(c)
		if not groups.has(key): groups[key]=[]
		groups[key].append(c)
	for g in groups.values():
		g.sort_custom(func(a,b): return a.year<b.year or a.year==b.year and a.id<b.id)
	return true

func open_samples():
	if not load_samples():
		read("固定样本库未找到或不完整")
		return
	choose(cards[5105])

func group_key(c):
	return JSON.stringify([c.world,c.country,c.kind])

func read_pen(path):
	var f=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>48000: return Core.new("")
	return Core.new(f.get_as_text().trim_prefix("\ufeff").replace("\r\n","\n"))

func library():
	return generic+presets.slice(generic.size()) if hidden_fields else presets

func titles():
	return library().map(func(x): return x.pen.title)

func pen_now():
	return library()[voice]

func switch_pen(i):
	voice=i
	read()

func change_mode(i):
	hidden_fields=i==1
	read()

func header(active):
	revision+=1
	if records and records.study==study: focus_event=records.selected
	tab=active
	if active!="记录": layer_view=false
	if active!="记录": group_view=-1
	if active!="记录": compiling=false
	records=null
	overview=null
	clear(page)
	var h=row(page)
	label(h,"文风研究台",28,TEAL)
	var live=current.id<0
	grow(label(h,"游戏实录" if live else "固定样本 · %d 篇"%cards.size(),16,MUTED))
	if current.get("observation"):
		btn(h,"观测总览",home,active=="预览")
		btn(h,"记录研究",open_records,active=="记录")
		btn(h,"实体路径与影响",open_paths)
		return
	if live:
		btn(h,"全流程预览",home,active=="预览")
		btn(h,"记录研究",open_records,active=="记录")
		btn(h,"种族文风",species,active=="种族")
		btn(h,"五国同题",open_voices)
	else:
		btn(h,"返回游戏实录",home)
	btn(h,"国家译笔",read,active in ["试读","文风","制作","学习","添加","出处","对照","连读"])
	btn(h,"综合测试",batch,active=="检查")

func open_voices():
	var studio=preload("res://game/editors/countries/voice_studio.gd").new()
	add_child(studio)
	studio.open()
	return studio

func sample_name(c):
	if c.id<0: return "%s  ·  %s  /  第%d年"%[c.country,c.home,c.year]
	return "%s  ·  第%d年  /  %s  #%d"%[c.home,c.year,c.world,c.id]

func options_for(kind,topic=""):
	return cards.filter(func(x): return x.kind==kind and (not topic or x.topic==topic))

func set_article(c):
	if c.id>=0 and current and current.id<0:
		live_settings={"pen":presets[voice],"blind":hidden_fields,"depth":depth}
		hidden_fields=false
	current=c
	if c.id<0:
		demo_annual=c.kind=="年报"
		demo_last=c.year
		demo_first=mini(demo_first,demo_last) if demo_annual else c.first
		var first=c.year if demo_annual else c.first
		if not study or not study.matches_article(demo_world.journal.world,demo_id,c.kind,first,demo_last):
			study=RecordWorkspace.Study.new().load_article(demo_world,demo_id,c,worlds[scenario])
			trial=null if c.get("observation") else Experiment.new(c.manuscript if c.has("manuscript") else Experiment.Manuscript.start(c,study.original),demo_id)
			focus_event=""
	if c.kind=="新题材": hidden_fields=true

func choose(c):
	set_article(c)
	read()

func filters():
	var h=row(panel(page,PAPER,16,12),10)
	pick(h,["按题材写","通用盲测"],int(hidden_fields),change_mode,150)
	pick(h,["国史长篇","国史单篇","年报","新题材"],KINDS.find(current.kind),func(i):
		var list=options_for(KINDS[i])
		if i==3: hidden_fields=true
		elif current.kind=="新题材": hidden_fields=false
		var same=list.filter(func(c): return c.home==current.home and c.world==current.world)
		choose(same[0] if same else list[0]),155)
	var topics=[]
	for c in options_for(current.kind):
		if c.topic not in topics: topics.append(c.topic)
	pick(h,topics,topics.find(current.topic),func(i): choose(options_for(current.kind,topics[i])[0]),265)
	var rows=options_for(current.kind,current.topic)
	var idx=rows.find(current)
	pick(h,rows.map(sample_name),idx,func(i): choose(rows[i]))
	btn(h,"换一篇  →",func(): choose(rows[(idx+1)%rows.size()]))
	btn(h,"试试新题材",func(): choose(cards[5170]))

func live_pair(tr,c,blind):
	if c.id>=0 or blind: return null
	var i=presets.find(tr)
	if i<0 or i>=generic.size(): return null
	var pair = {"specific":tr,"general":generic[i]}
	for id in Editions.catalog():
		if Editions.catalog()[id].slot==i:
			pair.reader = id
			pair.skill = Editions.catalog()[id].skill
			break
	return pair

func translate_trial(tr,c,blind,history,pair,experiment=null):
	if c.id>=0: return tr.translate(c,history,blind)
	var writing=experiment
	var index=-1
	if current.id==c.id:
		if not writing: writing=trial
		index=trial.choice-1
	if not writing and c.has("manuscript"):
		writing=Editions.Writing.new(c.manuscript,demo_id)
	if not writing: return Editions.render(pair,c,history) if pair else tr.translate(c,history,blind)
	if pair: return Editions.compose(pair,writing,history,index)
	var packet=writing.draft(index)
	var r=tr.translate(Experiment.Manuscript.for_pen(packet),history,blind)
	r.pen="" if r.original else tr.pen.title
	return writing.finish(packet,r)

func step_trial(tr,c,blind,history,pair):
	var result=translate_trial(tr,c,blind,history,pair)
	history.append(result.record)
	while history.size()>depth: history.pop_front()
	return result

func replay(tr,c,blind,experiment=null):
	var history=[]
	var pair=live_pair(tr,c,blind)
	var group=live_years() if c.id<0 and c.kind=="年报" else groups.get(group_key(c),[])
	if depth:
		for past in group:
			if past.id==c.id: break
			step_trial(tr,past,blind,history,pair)
	var r=translate_trial(tr,c,blind,history,pair,experiment)
	r.recent=history
	return r

func summary(r):
	if r.error: return "沿用底稿  ·  "+r.error
	if r.original: return "这支译笔未改写此稿，沿用底稿"
	if r.get("pen",""): return "%s    /    %d 字"%[r.pen,r.text.length()]
	if r.text==current.text: return "输出与底稿相同"
	return "已生成   %d 字"%r.text.length()

func read(message=""):
	header("试读")
	if current.id<0: live_filters()
	else: filters()
	var actions=row(page)
	btn(actions,"制作译笔",func(): edit(pen_now(),voice))
	btn(actions,"从样稿学习",func(): learn())
	btn(actions,"＋ 添加译笔",func(): style_edit(true))
	if current.id<0:
		btn(actions,"国家处境",open_context)
		grow(label(actions,"试写只影响研究台，正式稿可在全流程预览中对照。",16,MUTED,true))
	else: grow(label(actions,"固定样本缺少逐条实录，返回游戏实录可查看全流程。",16,MUTED,true))
	var tr=pen_now()
	var r=replay(tr,current,hidden_fields)
	var columns=tall(row(page,18))
	var left=panel(columns)
	var right=panel(columns,Color("f9fffc"))
	var lh=row(left)
	grow(label(lh,"种族混写稿" if r.has("packet") else "基础文稿",24))
	btn(lh,"事实与出处",func(): inspect(r))
	var rh=row(right)
	label(rh,"国家译文",24,TEAL)
	pick(rh,titles(),voice,switch_pen)
	btn(rh,"文风设置",func(): style_edit(false))
	var meta="%s    /    %s    ·    第 %d 年    /    %d 字"%[current.home,current.topic,current.year,current.text.length()]
	if current.id<0:
		meta="%s    /    %s    ·    %s    /    %d 字"%[current.home,current.topic,"年鉴导语" if demo_annual else "国史正文",r.packet.species.text.length()]
	label(left,meta,17,MUTED,true)
	label(right,summary(r),17,RED if r.error else MUTED,true)
	tall(area(left,r.packet.species.text if r.has("packet") else current.text,100,true,21))
	tall(area(right,r.text,100,true,21))
	var tools=row(page)
	btn(tools,"各族对照",compare)
	btn(tools,"连续四年",sequence)
	if not message: message="独立演示局 · 不读写存档" if current.id<0 else "固定样本"
	grow(label(tools,message,17,TEAL,true))
	label(tools,"记忆",17,MUTED)
	pick(tools,["关闭","1 篇","2 篇","3 篇","4 篇","5 篇","6 篇","7 篇","8 篇","9 篇","10 篇"],depth,func(i):
		depth=i
		read(),120)
	btn(tools,"另存为自定义",func(): style_edit(false,true))
	if hidden_fields: label(page,"盲测仅提供正文和通用语义。自定义译笔若依赖专用字段，将提示出错并保留底稿。",16,MUTED)

func inspect(r):
	header("出处")
	var h=row(page)
	grow(label(h,"事实与出处    /    "+sample_name(current),22))
	btn(h,"返回试读",read,true)
	var p=scroll(page)
	for pair in [["译笔可读内容",{"text":current.text,"events":Core.meaning(current.text)} if hidden_fields else r.record.merged({"text":current.text},true)],["短期记忆",r.recent],["记录索引  ·  仅供核对",current.refs]]:
		var b=panel(p)
		label(b,pair[0],21,TEAL)
		area(b,JSON.stringify(pair[1],"  ",false),260,true,17)
	if current.has("passages"):
		var b=panel(p)
		label(b,"分段出处  ·  关键记录与补充依据",21,TEAL)
		area(b,JSON.stringify(current.passages,"  ",false),280,true,17)
	if originals.has(str(int(current.id))):
		label(panel(p),"旧稿参考\n"+originals[str(int(current.id))],18,INK,true)

func compare():
	header("对照")
	var h=row(page)
	grow(label(h,"同稿对照   /   "+sample_name(current),22))
	btn(h,"返回试读",read,true)
	var p=scroll(page)
	var all_pens=library()
	for i in range(-1,all_pens.size()):
		var b=panel(p,PAPER if i<0 else TINT)
		var bar=row(b)
		grow(label(bar,"基础文稿" if i<0 else titles()[i],21,TEAL))
		if i>=0: btn(bar,"选用这支笔",switch_pen.bind(i))
		var r={"text":current.text,"error":""} if i<0 else replay(all_pens[i],current,hidden_fields)
		if r.error: label(b,r.error,17,RED,true)
		label(b,r.text,19,INK,true)

func sequence():
	header("连读")
	var h=row(page)
	grow(label(h,"连续四年   /   "+pen_now().pen.title,23))
	btn(h,"返回试读",read,true)
	var group=live_years().slice(1) if current.id<0 else groups.get(JSON.stringify([current.world,current.country,"年报"]),[])
	if group.size()<4 and current.id>=0: group=groups[group_key(cards[1352])]
	var stop=17 if current.id==5105 else maxf(4,current.year)
	var first=0
	while first+4<group.size() and group[first+3].year<stop: first+=1
	var p=scroll(page)
	for c in group.slice(first,first+4):
		var r=replay(pen_now(),c,hidden_fields)
		var b=panel(p)
		var bar=row(b)
		grow(label(bar,"%s   ·   第%d年    /    %s"%[c.home,c.year,c.topic],20,TEAL))
		btn(bar,"打开此稿",choose.bind(c))
		var h2=row(b,32)
		label(h2,c.text,19,INK,true)
		label(h2,r.error if r.error else r.text,19,RED if r.error else INK,true)

func simulate():
	if not demo_world:
		demo_world=Sim.new(scenario<=1)
		var maps=demo_world.cfg.world_maps.regional
		worlds=["史书示例","连山"]+maps.presets.keys()+[ENTITY_MAP,FOREST_MAP,FAITH_MAP]
		if scenario==0:
			demo_world.start_history_demo()
		elif scenario==1:
			demo_world.start(worlds[scenario])
		elif worlds[scenario]==ENTITY_MAP:
			demo_world=preload("res://labs/translator/records/entity_demo.gd").world()
			demo_id="originium"
			demo_first=0
			demo_last=1
			demo_annual=true
		elif worlds[scenario] in [FOREST_MAP,FAITH_MAP]:
			var forest = worlds[scenario]==FOREST_MAP
			demo_world = RecordSamples.forest() if forest else RecordSamples.faith(true)
			if not demo_world:
				select_world(0)
				read("史料样本初始化失败，已返回史书示例")
				return
			demo_id = demo_world.order.front()
			demo_first = 0
			demo_last = demo_world.turn-1
			demo_annual = true
		else:
			var key=worlds[scenario]
			if not RecordSamples.configure_preset(demo_world,key):
				select_world(0)
				read("地图初始化失败，已返回史书示例")
				return
			demo_world.start(key)
		if worlds[scenario] not in [FOREST_MAP,FAITH_MAP]:
			for n in (4 if worlds[scenario]==ENTITY_MAP else 60): demo_world.step()
	var ids=Entities.countries(demo_world)
	if demo_id not in ids:
		demo_id="tuomatou" if "tuomatou" in demo_world.order else demo_world.order[0]
	hidden_fields=false
	choose_reader(ids.find(demo_id))

func choose_reader(index):
	demo_id=Entities.countries(demo_world)[index]
	var pair=Editions.for_country(demo_world.journal.pages,demo_id) if demo_id in demo_world.order else null
	voice=pair.slot if pair else 0
	show_live()

func select_world(index):
	scenario=index
	demo_world=null
	study=null
	yearly.clear()
	simulate()

func last_record():
	if demo_id not in demo_world.order: return Adapter.Chronicle.last_year(demo_world.journal.entity_pages,demo_id,demo_world.turn-1)
	return demo_world.nations.get(demo_id,{}).get("fell",demo_world.turn-1)

func show_live():
	demo_last=mini(demo_last,last_record())
	demo_first=mini(demo_first,demo_last)
	if demo_annual:
		set_article(live_years()[demo_last])
	else:
		set_article(Adapter.volume(demo_world,demo_id,demo_first,demo_last))
	if current.get("observation") and tab!="记录": tab="预览"
	match tab:
		"记录": open_records()
		"种族": species()
		"预览": home()
		"检查": batch()
		_: read()

func home():
	if current.id>=0:
		tab="预览"
		if live_settings and presets.has(live_settings.pen):
			voice=presets.find(live_settings.pen)
			hidden_fields=live_settings.blind
			depth=live_settings.depth
			show_live()
		else: simulate()
		return
	header("预览")
	live_filters()
	overview=Overview.new()
	if current.get("observation"): overview.build_observation(self)
	else: overview.build(self)

func open_paths():
	open_records()
	records.set_mode(2)

func species():
	header("种族")
	live_filters()
	overview=Overview.new()
	overview.build_species(self)

func open_context():
	open_records()
	records.show_tab(4)
	if not records.scene: status.text="本篇没有匹配的国家处境。可选「南海」利维坦联合众国，查看建国之初的内陆立约。"

func open_review():
	open_records()
	records.show_tab(4)
	records._toggle_review()

func open_sources():
	open_records()
	records.usage.select(1)
	records.refresh()

func open_records():
	if current.id>=0: return
	header("记录")
	records=RecordWorkspace.new()
	records.build(self,live_filters())

func live_years():
	if not yearly.has(demo_id):
		var rows=[]
		for n in last_record()+1:
			rows.append(Adapter.annual(demo_world,demo_id,n))
		yearly[demo_id]=rows
	return yearly[demo_id]

func live_filters():
	var bar=row(panel(page,PAPER,16,10))
	var ids=Entities.countries(demo_world)
	pick(bar,worlds,scenario,select_world,150).tooltip_text="林歌分摊和合流解体提供地块、人口与国家史料。实体试验模拟四年，史书示例沿用历史规则。"
	pick(bar,ids.map(func(k): return Entities.name(demo_world,k)),ids.find(demo_id),choose_reader)
	var observing=current.get("observation",false)
	pick(bar,["观测汇总","逐年观测"] if observing else ["国史","年鉴"],int(demo_annual),func(i):
		demo_annual=i==1
		show_live(),150 if observing else 115)
	var years=["初始观测" if observing else "建国之初"]
	for i in range(1,last_record()+1): years.append("第 %d 年"%i)
	if not demo_annual:
		pick(bar,years,demo_first,func(i):
			demo_first=i
			demo_last=maxi(demo_last,i)
			show_live(),144)
		label(bar,"至",16,MUTED)
	pick(bar,years,demo_last,func(i):
		demo_last=i
		demo_first=mini(demo_first,i)
		show_live(),144)
	if tab=="试读":
		pick(bar,["游戏译笔","通用盲测"],int(hidden_fields),change_mode,152)
	if not observing and tab in ["预览","试读"]:
		btn(bar,"固定样本库",open_samples)
	return bar

func style_edit(fresh=false,fork=false):
	header("添加" if fresh else "文风")
	var h=row(page)
	draft_id=-1 if fresh or fork or voice<generic.size() else voice
	var tr=Core.new(EMPTY) if fresh else pen_now()
	grow(label(h,"添加译笔" if fresh else "文风设置   /   "+tr.pen.title,23))
	btn(h,"导入 .pen",import_file)
	btn(h,"取消",read)
	btn(h,"保存并试读" if draft_id>=0 else "另存并试读",save_style,true)
	var cols=tall(row(page,18))
	var form=panel(cols)
	var b=panel(cols,Color("f9fffc"))
	label(b,"试读   /   "+current.home+"   ·   "+current.topic,21,TEAL,true)
	status=label(b,"",17,MUTED,true)
	preview=tall(area(b,"",90,true,20))
	var identity=row(form)
	label(identity,"译笔名")
	var title="" if fresh else tr.pen.title+(" · 副本" if draft_id<0 else "")
	race_name=field(identity,title,"输入译笔名称",50)
	race_name.text_changed.connect(func(_value): refresh_style())
	if fresh:
		var from_line=row(form)
		label(from_line,"译笔来源")
		pick(from_line,["从基础文稿开始"]+titles(),0,func(i): style_source(Core.new(EMPTY) if not i else library()[i-1]))
	source_box=scroll(form)
	style_source(tr)
	if fresh: race_name.grab_focus()

func style_source(tr):
	clear(source_box)
	draft=Core.new(tr.export_source())
	profile=Style.clean(draft.pen.profile)
	for pair in [["Base","Person"],["Bias","Focus"],["Special"]]:
		var h=row(source_box)
		for k in pair:
			var cell=col(h,5)
			label(cell,CAPTIONS[k],17,MUTED)
			pick(cell,Style.OPTIONS[k],Style.OPTIONS[k].find(profile[k]),set_style.bind(k))
	var me=field(source_box,profile.Self,"自称（人称选「自定义」时生效）",16)
	me.text_changed.connect(set_extra.bind("Self"))
	var phrase=field(source_box,profile.Phrase,"短评、开场或收尾，可用 {人称} 和 {族名}",60)
	phrase.text_changed.connect(set_extra.bind("Phrase"))
	label(source_box,"用词替换   ·   每行一组，例如  辖地 → 分区",17,MUTED)
	var words=area(source_box,profile.Words,95)
	words.text_changed.connect(func(): set_extra(words.text,"Words"))
	if draft.params: label(source_box,"译笔参数",19,TEAL)
	for k in draft.params:
		var h=row(source_box)
		label(h,k,17)
		field(h,draft.params[k]).text_changed.connect(set_param.bind(k))
	refresh_style()

func set_style(i,key):
	set_extra(Style.OPTIONS[key][i],key)

func set_extra(value,key):
	profile[key]=value
	refresh_style()

func set_param(value,key):
	draft.params[key]=value
	refresh_style()

func refresh_style():
	if profile.Words.length()>320:
		status.text="词表最多 320 字"
		return
	draft.pen.title=race_name.text.strip_edges() if race_name.text.strip_edges() else "新种族"
	draft.pen.profile=Style.clean(profile)
	var r=replay(draft,current,hidden_fields)
	preview.text=r.text
	status.text=summary(r)

func save_style():
	if not race_name.text.strip_edges() or profile.Words.length()>320:
		status.text="请填写译笔名，并将词表控制在 320 字以内。"
		return
	var src=RegEx.create_from_string("(?m)^\\s*// @name [^\\n]*").sub(draft.export_source(),"",true)
	save_pen("// @name "+race_name.text.strip_edges()+"\n"+src.strip_edges())

func save_pen(src):
	var pen=Core.new(src)
	if pen.error or not pen.pen.title:
		status.text=pen.error if pen.error else "请设置 // @name 译笔名"
		return
	for i in presets.size():
		if i!=draft_id and presets[i].pen.title==pen.pen.title:
			status.text="名称已存在，请给新译笔换个名字。"
			return
	var path=files[draft_id-generic.size()] if draft_id>=generic.size() else ROOT.path_join(str(Time.get_ticks_usec())+"_"+pen.pen.title.sha256_text().left(12)+".pen")
	if not store_file(path,src): return
	if draft_id>=generic.size():
		presets[draft_id]=pen
		voice=draft_id
	else:
		files.append(path)
		presets.append(pen)
		voice=presets.size()-1
	read("已保存到本机")

func store_file(path,data):
	var file=FileAccess.open(path,FileAccess.WRITE)
	if not file or not file.store_string(data):
		status.text="写入失败，请检查保存位置。"
		return false
	file.close()
	status.text="已保存"
	return true

func export_file(src,filename="自定义.pen"):
	file_picker(true,func(path): store_file(path,src),filename)

func import_file():
	file_picker(false,func(path):
		var tr=read_pen(path)
		if tr.error:
			status.text="无法导入  ·  "+tr.error
			return
		edit(tr,-1))

func edit(tr,id):
	header("制作")
	draft_id=id if id>=generic.size() else -1
	var h=row(page)
	pick(h,titles(),id,func(i): edit(library()[i],i))
	btn(h,"新建空白译笔",func(): edit(Core.new(EMPTY),-1))
	btn(h,"导入 .pen",import_file)
	btn(h,"导出草稿",func(): export_file(editor.text))
	if draft_id>=0: btn(h,"移除译笔",func(): dialog("从本机移除「"+presets[draft_id].pen.title+"」？",remove_pen))
	var cols=tall(row(page,16))
	var l=panel(cols)
	var b=panel(cols,Color("f9fffc"))
	label(l,"译笔源码    /    .pen",21,TEAL)
	var src=tr.export_source()
	if id>=0 and id<generic.size(): src=src.replace("// @name "+tr.pen.title,"// @name "+tr.pen.title+" · 副本")
	editor=tall(area(l,src,110,false,17))
	label(l,"内置笔保存为副本。用 // @option 参数名=默认值 声明可调参数。",16,MUTED,true)
	label(b,"译笔输入   /   "+current.topic+"   ·   "+current.home,20,TEAL)
	area(b,trial.draft(trial.choice-1).species.text if current.id<0 else current.text,160,true,18)
	status=label(b,"",17,RED,true)
	preview=tall(area(b,"",90,true,19))
	var bar=row(page)
	btn(bar,"运行草稿",run_draft,true)
	btn(bar,"保存并试读",func(): save_pen(editor.text))
	btn(bar,"撤销未保存修改",func():
		editor.text=src
		run_draft())
	grow(label(bar,"当前为通用盲测" if hidden_fields else "当前为按题材写",17,MUTED))
	btn(bar,"返回试读",read)
	run_draft()

func run_draft():
	var tr=Core.new(editor.text)
	var r=replay(tr,current,hidden_fields) if not tr.error else {"text":current.text,"error":tr.error}
	status.text=summary(r)
	status.add_theme_color_override("font_color",RED if r.error else TEAL)
	preview.text=r.text

func remove_pen():
	var i=draft_id-generic.size()
	if i<0: return
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(files[i]))!=OK:
		status.text="未能删除文件"
		return
	files.remove_at(i)
	presets.remove_at(draft_id)
	voice=0
	read("已移除")

var examples=[]
var answers=[]
var learned
var output_box
var held
var generated

func learn(demo=true):
	if demo and not load_samples(): demo=false
	header("学习")
	var c=cards[1337] if demo else current
	var pool=options_for(c.kind,c.topic)
	if c.id<0: pool=live_years().filter(func(x):return x.topic==c.topic) if c.kind=="年报" else [c]
	var h=row(page)
	grow(label(h,"从两篇同题样稿归纳规则    /    "+c.topic,22,TEAL))
	btn(h,"用当前题材",func(): learn(false))
	btn(h,"载入示范",func(): learn(true))
	if pool.size()<2:
		label(panel(page),"这个题材没有两份可比较的底稿。请选择其他题材。")
		return
	var second=pool[0] if pool[0]!=c else pool[1]
	if demo:
		for x in pool:
			if x.facts.get("年数")==6 and x.facts.get("人数")==2: second=x
	examples=[c,second]
	answers=[]
	var cols=row(page,16)
	for i in 2:
		var b=panel(cols)
		pick(b,pool.map(sample_name),pool.find(examples[i]),select_example.bind(i,pool))
		var base=area(b,examples[i].text,100,true,17)
		label(b,"期望译文 "+str(i+1),17,MUTED)
		var f=examples[i].facts
		var sample="咱们从%d个区开到%d个区，怎么群里还是%d个人啊？"%[f.原辖,f.今辖,f.人数] if demo else ""
		answers.append(area(b,sample,96,false,18))
		answers[i].set_meta("source_text",base)
		answers[i].text_changed.connect(clear_inference)
	var bar=row(page)
	btn(bar,"从两篇归纳规则",infer.bind(pool),true)
	status=label(bar,"只比对所填的两份译文，识别固定措辞、字段、列表和重复符号。",17,MUTED,true)
	output_box=scroll(page)
	if demo: infer(pool)

func clear_inference():
	clear(output_box)
	status.text="修改后请重新归纳"

func select_example(index,i,pool):
	examples[i]=pool[index]
	answers[i].get_meta("source_text").text=examples[i].text
	answers[i].text=""
	clear_inference()

func infer(pool):
	clear(output_box)
	learned=Learn.new()
	var issue=learned.infer(examples[0],examples[1],answers[0].text,answers[1].text)
	if issue:
		status.text=issue
		return
	status.text="已找到规则。可更换候选字段，再看第三篇的结果。"
	var b=panel(output_box)
	var unseen=pool.filter(func(x): return x not in examples)
	if not unseen: unseen=examples
	held=unseen[0]
	var h=row(b)
	label(h,"换一篇试写")
	pick(h,unseen.map(sample_name),0,func(i):
		held=unseen[i]
		predict())
	btn(h,"送到制作",func():
		set_article(held)
		hidden_fields=false
		edit(Core.new(learned.source()),-1),true)
	btn(h,"导出规则",func(): export_file(learned.source()))
	generated=label(b,"",19,TEAL,true)
	for p in learned.parts:
		if p.has("choices") and p.choices.size()>1:
			var line=row(b)
			label(line,"候选字段",16,MUTED)
			pick(line,p.choices,0,set_prediction.bind(p))
	predict()

func set_prediction(index,p):
	p.index=index
	predict()

func predict():
	var r=Core.new(learned.source()).translate(held)
	generated.text=held.text+"\n"+(r.error if r.error else r.text)

const SCOPES=["当前题材","国史长篇","国史","年报","新题材","全部文稿"]
const STATES=["所有结果","出错","沿用原稿","原文未变","译文重复","生成译文"]
var scope=0
var results=[]
var report_box
var report_rows
var filtered=[]
var offset=0
var run_button

func batch():
	header("检查")
	results=[]
	if current.id<0:
		live_filters()
		var tools=row(page)
		btn(tools,"分层对照",home)
		btn(tools,"事实与出处",func(): inspect(replay(pen_now(),current,hidden_fields)))
		btn(tools,"核对传稿",open_review)
		btn(tools,"各族对照",compare)
		btn(tools,"连续四年",sequence)
	var h=row(panel(page))
	pick(h,titles(),voice,func(i):
		voice=i
		batch())
	pick(h,["游戏译笔" if current.id<0 else "按题材写","通用盲测"],int(hidden_fields),func(i):
		hidden_fields=i==1
		batch(),160)
	if current.id<0:
		label(h,"本国逐年年鉴 · 含建国之初" if demo_annual else "当前国史区间",17,MUTED)
	else:
		pick(h,SCOPES,scope,func(i):
			scope=i
			batch(),175)
	run_button=btn(h,"开始检查",run_batch,true)
	var context=current.country+" · "+worlds[scenario] if current.id<0 else "当前题材为「"+current.topic+"」"
	status=label(page,context+"。检验将按同国、同世界、同类型的时间顺序重放，记忆 %d 篇。"%depth,18,MUTED,true)
	report_box=tall(col(page))
	if current.id<0:
		overview=Overview.new()
		overview.build_checks(self,report_box)

func run_batch():
	var token=revision
	run_button.disabled=true
	clear(report_box)
	results=[]
	var seen={}
	var tr=pen_now()
	var done=0
	var errors=0
	var fallback=0
	var start=Time.get_ticks_msec()
	var live=current.id<0
	var pair=live_pair(tr,current,hidden_fields)
	var batches=[live_years()] if live and demo_annual else ([[current]] if live else groups.values())
	for group in batches:
		var history=[]
		if not live and scope in [1,2,3,4] and group[0].kind!=SCOPES[scope]: continue
		if not live and scope==0 and group[0].kind!=current.kind: continue
		for c in group:
			var r=step_trial(tr,c,hidden_fields,history,pair)
			done+=1
			if Time.get_ticks_msec()-start>=30:
				status.text="已重放 %d 篇    ·    切换页面可中止"%done
				await get_tree().process_frame
				if revision!=token: return
				start=Time.get_ticks_msec()
			if not live and scope==0 and c.topic!=current.topic: continue
			var state=1 if r.error else (2 if r.original else (3 if r.text==c.text else 5))
			if state==1: errors+=1
			if state==2: fallback+=1
			var entry={"id":int(c.id),"底稿":c.text,"译文":r.text,"错误":r.error,"结果":STATES[state],"重复":false}
			if state==5 and seen.has(r.text):
				entry["重复"]=true
				seen[r.text]["重复"]=true
			if state==5: seen[r.text]=entry
			results.append(entry)
	status.text="共 %d 篇    /    出错 %d    /    沿用原稿 %d    /    译文重复 %d"%[results.size(),errors,fallback,results.filter(func(x):return x["重复"]).size()]
	run_button.disabled=false
	var bar=row(report_box)
	pick(bar,STATES,0,filter_report,200)
	grow(label(bar,"点击条目返回试读",17,MUTED))
	btn(bar,"导出检验明细",func(): export_file(JSON.stringify(results),"检验明细.json"))
	report_rows=tall(col(report_box))
	filter_report(0)

func filter_report(i):
	filtered=results.filter(func(r): return not i or r["结果"]==STATES[i] or i==4 and r["重复"])
	report_page(0)

func report_page(n):
	clear(report_rows)
	offset=n
	var p=scroll(report_rows)
	for r in filtered.slice(offset,offset+25):
		var c=cards[r.id] if r.id>=0 else (current if r.id==-1 else live_years()[-r.id-2])
		var b=panel(p,PAPER,16,12)
		var h=row(b)
		btn(h,sample_name(c),choose.bind(c))
		label(h,c.topic+"    /    "+r["结果"]+(" · 重复" if r["重复"] else ""),17,MUTED)
		label(b,r["错误"] if r["错误"] else r["译文"].left(120),17,RED if r["错误"] else INK,true)
	var bottom=row(report_rows)
	btn(bottom,"上一页",report_page.bind(n-25)).disabled=n==0
	label(bottom,"%d – %d  /  %d"%[mini(n+1,filtered.size()),mini(n+25,filtered.size()),filtered.size()])
	btn(bottom,"下一页",report_page.bind(n+25)).disabled=n+25>=filtered.size()
