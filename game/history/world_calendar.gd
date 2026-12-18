extends RefCounted
## 年份只用于显示。所有回放、实录引用和时间轴位置始终使用原来的轮次。
const MAX_NAME = 8
const MAX_START = 999999
var title = ""
var start = 0
var yuan = false
var countries = {}


static func valid_name(value):
	return value is String and value.length() <= MAX_NAME and value == value.strip_edges().strip_escapes()


static func valid(value):
	if not value is Dictionary or not value.has_all(["name","start","yuan","countries"]) or value.size()!=4: return false
	if not valid_name(value.name) or not value.yuan is bool: return false
	var n = value.start
	if not (n is int or n is float) or not is_finite(n) or n<0 or n>MAX_START or n!=int(n): return false
	if not value.countries is Dictionary or value.countries.size()>512: return false
	for id in value.countries:
		if not id is String or not id or not valid_name(value.countries[id]) or not value.countries[id]: return false
	return true


func _init(value={}):
	if not valid(value): return
	title = value.name
	start = int(value.start)
	yuan = value.yuan
	countries = value.countries.duplicate()


static func from_creation(creation):
	var data = creation.get("data") if creation is Dictionary else null
	var profile = data.get("profile") if data is Dictionary else null
	return new(profile.get("calendar") if profile is Dictionary else null)


func date(round_index,short=false):
	var n = start+int(round_index)
	if not title: return "第%d年" % n
	var suffix = "元年" if yuan and n==1 else "%d年" % n
	return suffix if short else title+suffix


func period(first,last):
	if first==last: return date(first)
	return date(first)+"至"+date(last,true)
