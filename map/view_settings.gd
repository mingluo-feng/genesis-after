extends RefCounted
## visibility 只存手动指定的图层强度。缺省时依次绘制数据、关系、标注。
const Metrics = preload("res://map/map_metrics.gd")
const Display = preload("res://map/display_layers.gd")


static func defaults():
	return {"labels":true,"places":false,"landmarks":true,"entities":true,"original":false,"rows":[]}


# 每个字母对应一层，类别内部顺序与各自数组一致。D 地表专题，M 指标，R 关系，L 文字。
static func stack_for(data):
	return data.get("stack","D".repeat(data.get("draws",[]).size())+"M".repeat(data.rows.size())+"R".repeat(data.get("relations",[]).size())+"L")


static func matches(order,metrics,relations,draws=0):
	return order is String and order.length()==metrics+relations+draws+1 and order.count("D")==draws and order.count("M")==metrics and order.count("R")==relations and order.count("L")==1


static func insert_layer(data,key):
	if data.has("stack"): data.stack += key


static func valid(data):
	if not data is Dictionary or not preload("real_view.gd").valid_layers(data.get("draws",[])): return false
	if not Display.Water.valid(data.get("water",{})): return false
	if data.size()!=6+int(data.has("water"))+int(data.has("draws"))+int(data.has("stack"))+int(data.has("lettering"))+int(data.has("relations"))+int(data.has("visibility"))+int(data.has("subject")): return false
	if data.has("relations") and (not data.relations is Array or data.relations.size()>Metrics.LIMIT or not data.relations.all(valid_relation)): return false
	if not Display.valid(data.get("visibility",{})): return false
	for key in ["labels","places","landmarks","entities","original"]:
		if not data.get(key) is bool: return false
	var rows = data.get("rows")
	if data.has("stack") and (not rows is Array or not matches(data.stack,rows.size(),data.get("relations",[]).size(),data.get("draws",[]).size())): return false
	if data.has("lettering") and not valid_ink(data.lettering): return false
	if data.has("subject") and (data.original or not valid_subject(data.subject)): return false
	return rows is Array and rows.size()<=Metrics.LIMIT and (not data.original or rows.is_empty()) and rows.all(Metrics.valid)


static func valid_subject(subject):
	if not subject is Dictionary or subject.size()!=2 or subject.get("mode") not in ["distribution","activity","deposits"]: return false
	var target = subject.get("target")
	if not target is String: return false
	if subject.mode=="deposits" and target.get_slice("/",0)!="country": return false
	if target in ["auto","wonder","country"]: return true
	if target.begins_with("wonder/"): return Metrics.Entities.valid_name(target.trim_prefix("wonder/"))
	if not target.begins_with("country/"): return false
	var id = target.trim_prefix("country/")
	return not id.strip_edges().is_empty() and id.length()<=128 and id==id.strip_escapes() and not "/" in id


static func valid_ink(d):
	return d is Dictionary and d.size()==3 and Metrics.BLENDS.has(d.get("blend")) and d.get("enabled") is bool and typeof(d.get("opacity")) in [TYPE_FLOAT,TYPE_INT] and d.opacity>=0 and d.opacity<=100


static func valid_relation(d):
	return d is Dictionary and d.size()==4+int(d.has("blend")) and Metrics.BLENDS.has(d.get("blend","normal")) and d.get("edge") is String and not d.edge.strip_edges().is_empty() and d.get("color") is String and d.color.length()==6 and Color.html_is_valid(d.color) and d.get("enabled") is bool and (d.get("opacity") is float or d.get("opacity") is int) and d.opacity>=0 and d.opacity<=100
