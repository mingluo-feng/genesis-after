extends RefCounted
## 视图保存手动调整的笔触。地块指定的材质和河道色带优先。
const COLORS = {
	"shallow":["浅海","098281"],"deep":["深海","022431"],
	"sand":["沙岸","f5d58c"],"coast":["岸线","faf0b8"],"sparkle":["波光","071f25"],"foam":["浪花","61856d"],
	"pool":["积水","52ada6"],"channel":["河道","227f8a"],"rim":["浅滩","ade3d9"],
	"core":["深色乘数","9cd1ed"],"ripple":["涟漪","2b362e"],"bank":["河岸","dbc98c"]}
const POWER = {"coast":"岸线","sparkle":"波光","foam":"浪花","ripple":"涟漪","bank":"河岸"}
const RIVER = ["channel","rim","core","ripple","bank"]


static func valid(data):
	if not data is Dictionary: return false
	for k in data:
		var value = data[k]
		if k=="margin":
			if not value is bool: return false
		elif COLORS.has(k):
			if not value is String or value.length()!=6 or not Color.html_is_valid(value): return false
		elif k is String and k.ends_with("_power") and POWER.has(k.trim_suffix("_power")):
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value) or value<0 or value>100: return false
		else: return false
	return true


static func apply(data,paper,rivers):
	paper.set_shader_parameter("extend_sea",data.get("margin",true))
	for key in COLORS:
		var color = Color(data.get(key,COLORS[key][1]))
		var value = Vector3(color.r,color.g,color.b)
		paper.set_shader_parameter("ink_"+key,value)
		if key in RIVER: rivers.set_shader_parameter("ink_"+key,value)
	for key in POWER:
		var name = key+"_power"
		var strength = data.get(name,100)*.01
		paper.set_shader_parameter(name,strength)
		if key in RIVER: rivers.set_shader_parameter(name,strength)
