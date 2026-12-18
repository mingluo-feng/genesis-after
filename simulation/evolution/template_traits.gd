extends RefCounted
## 把已有的属性表、特性开关和规律表投影到演化特性。所有编辑都在副本上进行。
const R = preload("rules.gd")
const KINDS = {"country":"国家","entity":"地区实体","wonder":"实体","species":"种族"}


static func _fail(reason):
	return R._fail(reason)


static func _name(id):
	return R._id(id) and id.strip_escapes()==id


static func _empty(kind,id,enabled):
	return {"format":R.TRAIT,"kind":kind,"id":id,"enabled":enabled,
		"attributes":{},"derived":{},"rules":{},"requires":[]}


static func _references(r):
	var refs = {}
	if r.has("响应"):
		var row = r["响应"]
		refs[row.effect] = true
		for c in row.get("conditions",[row]):
			if c.get("source")=="species": refs[c.field] = true
	else:
		for k in ["目标","来源"]:
			if r.has(k): refs[r[k]] = true
		for k in ["公式","条件"]:
			if not r.get(k) is String: continue
			for token in R.Formula.references().search_all(r[k]):
				var ref = token.get_string()
				if ref.begins_with("A."): refs[ref.substr(2)] = true
	return refs


# 宿主在编译时只需要开关与来源。编辑器另取包含规律和依赖的可携带副本。
static func compose(kind,data,details=false):
	var tags = data["特性"]
	var fields = data["属性"]
	var owners = data.get("归属",{})
	if not owners is Dictionary: return _fail("属性归属表无效")
	var local = {}
	var items = {}
	for id in tags:
		if not _name(id): return _fail("特性名称无效")
		items[id] = _empty(kind,id,tags[id])
	var slots = data.get("互斥",{})
	if not slots is Dictionary: return _fail("特性互斥组无效")
	for id in slots:
		if not items.has(id) or not _name(slots[id]): return _fail("特性互斥组无效 · "+str(id))
		items[id].exclusive = slots[id]
	for k in owners:
		if not fields.has(k) or not items.has(owners[k]): return _fail("属性或所属特性不存在 · "+str(k))
		if fields[k] is Dictionary and fields[k].get("类型")=="核心": return _fail("核心属性必须归国家持有 · "+k)
	for k in fields:
		if owners.has(k): items[owners[k]].attributes[k] = fields[k]
		else: local[k] = true
	for key in data["规律"]:
		var row = data["规律"][key]
		if not row is Dictionary: return _fail("规律无效 · "+str(key))
		var tag = row.get("特性","")
		if not tag is String or (tag and not items.has(tag)): return _fail("规律所属特性不存在 · "+str(key))
		if details and tag:
			var rule = row.duplicate(true)
			rule.erase("特性")
			items[tag].rules[key] = rule
			for k in _references(rule):
				if fields.has(k) and owners.get(k)!=tag and k not in items[tag].requires:
					items[tag].requires.append(k)
	var plan = R.compose(kind,"template",items.values(),local.keys())
	if details and plan.ok:
		plan.items = items.duplicate(true)
		if kind=="species":
			for f in plan.items.values():
				f.links = {}
				for k in f.requires: f.links[k] = fields[k].name
	return plan


static func _result(data):
	if not data.get("归属",{}): data.erase("归属")
	if not data.get("互斥",{}): data.erase("互斥")
	return {"ok":true,"data":data}


static func package(data,id,fields,rules,merge=false):
	if not _name(id): return _fail("请填写特性名称")
	if data["特性"].has(id)!=merge: return _fail("请选择已有特性" if merge else "同名特性已存在 · "+id)
	var copy = data.duplicate(true)
	if not merge: copy["特性"][id] = true
	for k in fields:
		if not copy["属性"].has(k) or copy.get("归属",{}).has(k) or copy["属性"][k].get("类型")=="核心":
			return _fail("属性已归属其他特性或不可打包 · "+k)
		copy.get_or_add("归属",{})[k] = id
	for k in rules:
		if not copy["规律"].has(k) or copy["规律"][k].get("特性",""): return _fail("规律不可打包 · "+k)
		copy["规律"][k]["特性"] = id
	return _result(copy)


static func remove(data,id,unload):
	if id not in data["特性"]: return _fail("请先选择特性")
	if not unload and not data["特性"][id]: return _fail("请先启用再拆解，避免意外激活规律")
	var copy = data.duplicate(true)
	copy["特性"].erase(id)
	copy.get("互斥",{}).erase(id)
	for k in copy["规律"].keys():
		if copy["规律"][k].get("特性")!=id: continue
		if unload: copy["规律"].erase(k)
		else: copy["规律"][k].erase("特性")
	var owners = copy.get("归属",{})
	for k in owners.keys():
		if owners[k]!=id: continue
		if unload:
			for key in copy["规律"]:
				if _references(copy["规律"][key]).has(k): return _fail("「%s」仍被「%s」引用" % [k,key])
			copy["属性"].erase(k)
		owners.erase(k)
	return _result(copy)


# 编辑旧表时保持属性归属同步。删掉特性开关仅解除归属，卸载必须显式操作。
static func rename(data,section,old,key=""):
	var owners = data.get("归属",{})
	if section=="属性" and owners.has(old):
		if key: owners[key] = owners[old]
		owners.erase(old)
	if section=="特性":
		var slots = data.get("互斥",{})
		if slots.has(old):
			if key: slots[key] = slots[old]
			slots.erase(old)
			if not slots: data.erase("互斥")
		for k in owners.keys():
			if owners[k]!=old: continue
			if key: owners[k] = key
			else: owners.erase(k)
	if not owners: data.erase("归属")


# 基底编辑器还允许只复制一项规律或属性。此时只带必要引用，显式复制整个特性才转移归属。
static func merge_into(copy,source,section,key,same):
	var added = {"属性":{},"特性":{},"规律":{}}
	added[section][key] = source[section][key]
	if section=="特性":
		for name in source["规律"]:
			var r = source["规律"][name]
			if r.get("特性")==key: added["规律"][name] = r
		for k in source.get("归属",{}):
			if source["归属"][k]!=key: continue
			if copy["属性"].has(k) and copy.get("归属",{}).get(k)!=key:
				return _fail("已有其他来源的属性 · "+k)
			added["属性"][k] = source["属性"][k]
			copy.get_or_add("归属",{})[k] = key
	for row in added["规律"].values():
		var tag = row.get("特性","")
		if tag: added["特性"][tag] = source["特性"][tag]
		for k in _references(row):
			var attr = source["属性"].get(k,{})
			if attr and attr.get("类型")!="核心": added["属性"][k] = attr
	for id in added["特性"]:
		var slot = source.get("互斥",{}).get(id,"")
		if copy["特性"].has(id) and copy.get("互斥",{}).get(id,"")!=slot: return _fail("互斥组不同 · "+id)
		if slot: copy.get_or_add("互斥",{})[id] = slot
	for group in added:
		for k in added[group]:
			if copy[group].has(k) and not same.call(copy[group][k],added[group][k]):
				return _fail(group+"「"+k+"」同名且设定不同，请先改名。")
		copy[group].merge(added[group].duplicate(true))
	return _result(copy)


static func attach(kind,data,value):
	if not R._shape(value,["format","kind","id","enabled","attributes","derived","rules","requires"],["links","exclusive"] if kind=="species" else ["exclusive"]) or value.format!=R.TRAIT or value.kind!=kind:
		return _fail("请选择同类宿主的演化特性")
	if not _name(value.id) or not value.enabled is bool or not value.attributes is Dictionary \
			or not value.derived is Dictionary or value.derived or not value.rules is Dictionary or not value.requires is Array:
		return _fail("特性格式无效")
	var item = value.duplicate(true)
	var id = item.id
	if data["特性"].has(id): return _fail("已有同名特性 · "+id)
	var copy = data.duplicate(true)
	copy["特性"][id] = item.enabled
	if item.has("exclusive"): copy.get_or_add("互斥",{})[id] = item.exclusive
	if kind=="species":
		var issue = _rebind(item,copy)
		if issue: return _fail(issue)
	for k in item.requires:
		if not k is String or not copy["属性"].has(k): return _fail("缺少外部属性 · "+str(k))
	for k in item.attributes:
		if not k is String or copy["属性"].has(k): return _fail("属性重名 · "+str(k))
		copy["属性"][k] = item.attributes[k]
		copy.get_or_add("归属",{})[k] = id
	for k in item.rules:
		var r = item.rules[k]
		if not k is String or not r is Dictionary or r.has("特性"): return _fail("特性规律格式无效")
		if copy["规律"].has(k): return _fail("规律或技能重名 · "+k)
		r["特性"] = id
		copy["规律"][k] = r
	var plan = compose(kind,copy)
	if not plan.ok: return plan
	# 宿主随后按自身字段、端口与上限完整校验，成功才替换草稿。
	return _result(copy)


# 种族属性编号只在本族内有意义。外部引用按名称匹配，内部引用随新编号一起迁移。
static func _rebind(item,data):
	if not item.get("links") is Dictionary or item.links.size()!=item.requires.size(): return "种族属性引用无效"
	var fields = data["属性"]
	var ids = {}
	for k in item.requires:
		if not k is String or not item.links.has(k) or not k.begins_with("attr_") or ids.has(k): return "种族属性引用无效"
		for field in fields:
			if fields[field].name==item.links[k]: ids[k] = field
		if not ids.has(k): return "缺少种族属性 · "+str(item.links[k])
	item.requires = ids.values()
	var assigned = {}
	var n = 1
	for k in item.attributes:
		if not k is String or not k.begins_with("attr_") or not k.substr(5).is_valid_int() or ids.has(k): return "种族属性编号无效"
		while fields.has("attr_"+str(n)) or assigned.has("attr_"+str(n)): n += 1
		ids[k] = "attr_"+str(n)
		assigned[ids[k]] = item.attributes[k]
	item.attributes = assigned
	var rows = {}
	n = data["规律"].size()
	for k in item.rules:
		var r = item.rules[k]
		if not r is Dictionary: return "种族规律格式无效"
		if r.has("响应"):
			var row = r["响应"]
			if not row is Dictionary or not row.get("effect") is String or not row.get("conditions",[]) is Array: return "响应格式无效"
			if row.effect.begins_with("attr_") and not ids.has(row.effect): return "未声明响应目标"
			row.effect = ids.get(row.effect,row.effect)
			for c in row.get("conditions",[row]):
				if not c is Dictionary or not c.get("field") is String: return "响应条件无效"
				if c.get("source")=="species":
					if c.field.begins_with("attr_") and not ids.has(c.field): return "未声明响应条件来源"
					c.field = ids.get(c.field,c.field)
			n += 1
			while data["规律"].has("响应"+str(n)): n += 1
			rows["响应"+str(n)] = r
		else:
			if not k is String or not k.begins_with("技能_"): return "技能编号无效"
			rows[k] = r
	item.rules = rows
	return ""
