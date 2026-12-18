extends RefCounted
## 主游戏与试读共用的纯文本接口。调用者提供一篇底稿及同一国更早的记录。
const Parser=preload("res://text_core/pen_parser.gd")
const Runtime=preload("res://text_core/pen_runtime.gd")
const Style=preload("res://text_core/style.gd")
const MATCHES=[
	["损失","饥荒|折损|少了|短缺|损失|不继|不足"],["恢复","重返|复归|恢复|接续|收回"],
	["中断","未成|中断|撤出|没有进展|未能"],["持平","相同|仍有|始终|一样多|未变"],
	["首次","首次|第一次|初成|初次"],["增加","增加|多存|添了|净增|取得|提高|新生|改良"]]
static var amount=RegEx.create_from_string(r"([一-龥]{1,12})(?:由|从)(\d+(?:\.\d+)?)([人份处口个项次年天座]?)(?:增加到|增至|升至|上升到|减至|减少到|降至|变为|变成|保持在)(\d+(?:\.\d+)?)([人份处口个项次年天座]?)")
static var breaks=RegEx.create_from_string("\\n\\n+")
var pen
var params={}
var source=""
var error=""

static func meaning(body):
	var result=[]
	for p in breaks.sub(body,"\n\n",true).split("\n\n"):
		var parts=[]
		for bit in p.split("。"):
			if bit.strip_edges(): parts.append(bit.strip_edges())
		# 同段多项读数不拆成多篇，也不把第一项的涨幅当成整段结论。
		var readings=[]
		var m=null
		for hit in amount.search_all(p):
			var unit=hit.get_string(3)
			if unit and hit.get_string(5) and unit!=hit.get_string(5): continue
			m=hit
			readings.append({"text":hit.get_string(),"before":float(hit.get_string(2)),
				"after":float(hit.get_string(4)),"unit":unit if unit else hit.get_string(5)})
		if readings.size()!=1: m=null
		var delta=snappedf(float(m.get_string(4))-float(m.get_string(2)),0.0001) if m else null
		var typ="记述"
		if m: typ="增加" if delta>0 else ("减少" if delta<0 else "持平")
		else:
			for row in MATCHES:
				if Array(row[1].split("|")).any(func(word): return word in p):
					typ=row[0]
					break
		var simple=m!=null and parts.size()==1 and m.get_end()==parts[0].length()
		result.append({"text":p,"readings":readings,"simple":simple,"context":p.left(m.get_start()) if simple else "",
			"first":parts[0] if parts else p,"rest":"。".join(parts.slice(1)),"type":typ,
			"metric":m.get_string(1) if m else "","before":float(m.get_string(2)) if m else null,
			"after":float(m.get_string(4)) if m else null,"unit":(m.get_string(5) if m.get_string(5) else m.get_string(3)) if m else "","delta":delta})
	return result

func _init(src):
	source=src.replace("\r\n","\n") if src is String else ""
	pen=Parser.new()
	error=pen.parse(source)
	params=pen.options.duplicate()

func translate(row,recent=[],blind=false,options={}):
	var a={"text":row.text,"events":meaning(row.text)}
	if not blind:
		a.merge({"kind":"","topic":"","country":"","world":"","home":"","year":0,"facts":{},"id":0})
		for k in a:
			if k!="events" and row.has(k): a[k]=row[k]
	var vm=Runtime.new()
	var raw=vm.run(pen,a,recent,blind,params.merged(options,true) if options else params) if not error else null
	var issue=error if error else vm.error
	var output=raw if raw else row.text
	if not issue and pen.profile:
		output=Style.render(output,pen,vm)
		if output.length()>10000:
			issue="文风处理后文字过长"
			output=row.text
	var original=issue!="" or (not raw and output==row.text)
	var record=a.duplicate()
	record.text=output
	record.tags=[] if original else vm.tags
	record.fields={} if original else vm.fields
	return {"text":output,"error":issue,"original":original,"record":record,"refs":row.get("refs",[])}

func step(row,history,limit=3,blind=false):
	var result=translate(row,history,blind)
	history.append(result.record)
	while history.size()>clampi(limit,0,10): history.pop_front()
	return result

func export_source():
	var lines=PackedStringArray()
	for line in source.split("\n"):
		if line.strip_edges().begins_with("// 文风设置 "): continue
		if line.strip_edges().begins_with("// @option "):
			var key=line.strip_edges().substr(11).get_slice("=",0)
			if params.has(key): line="// @option "+key+"="+str(params[key])
		lines.append(line)
	var out="\n".join(lines).strip_edges()
	if pen.profile: out+="\n// 文风设置 "+JSON.stringify(pen.profile)
	return out
