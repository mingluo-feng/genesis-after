extends RefCounted
## 定义表按 UUID 索引。枚举的合法项属于类型。null 是无，removed 是移除标记。
const NUMBER = ["int","real"]

static func uuid():
	var b = Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 15) | 64
	b[8] = (b[8] & 63) | 128
	var h = b.hex_encode()
	return "-".join([h.left(8),h.substr(8,4),h.substr(12,4),h.substr(16,4),h.right(12)])

static func valid_id(id):
	if not id is String or id.length()!=36: return false
	var parts = id.split("-")
	if parts.size()!=5: return false
	for i in 5:
		if parts[i].length()!=[8,4,4,4,12][i] or not parts[i].is_valid_hex_number() or "+" in parts[i]: return false
	return true

static func numeric(v):
	return (v is int or v is float) and is_finite(v)

static func accepts(type,v):
	match type:
		"int": return numeric(v) and v==floor(v) and abs(v)<=9007199254740991
		"real": return numeric(v)
		"bool": return v is bool
		"text": return v is String
	return type is Array and v is String and v in type

static func valid(d):
	if not d is Dictionary or not d.get("name") is String or not d.name.strip_edges() or not d.has("base"): return false
	var t = d.get("type")
	if t is Array:
		if not t or not t.all(func(s):return s is String and s!="" and t.count(s)==1): return false
	elif t not in ["int","real","bool","text"]: return false
	return d.base==null or accepts(t,d.base)

static func same(a,b):
	return a.name==b.name and typeof(a.type)==typeof(b.type) and a.type==b.type and a.base==b.base

static func define(defs,d,previous=""):
	if not valid(d): return ""
	if defs.has(previous) and same(defs[previous],d):
		defs[previous] = d.duplicate(true)
		return previous
	var id = uuid()
	defs[id] = d.duplicate(true)
	return id

static func peek(defs,holder,id):
	if holder.get("removed",{}).has(id): return null
	return holder.get("values",{}).get(id,defs[id].base)

static func read(defs,holder,id):
	var v = peek(defs,holder,id)
	if not holder.get("removed",{}).has(id):
		holder.get_or_add("values",{}).get_or_add(id,v)
	return v

static func erase_value(holder,id):
	holder.get_or_add("values",{}).erase(id)
	holder.get_or_add("removed",{})[id] = true
