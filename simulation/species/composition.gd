extends RefCounted
## 种族以属性编号和技能编号引用内容。响应沿用原列表顺序，编辑时归属跟随对应的行。
const Traits = preload("../evolution/template_traits.gd")
const R = Traits.R


static func flat(profile):
	var env = profile.get("habitat",{})
	var meta = profile.get("组合",{})
	var data = {"特性":meta.get("特性",{}),"属性":env.get("attributes",{}),"规律":{},"归属":meta.get("归属",{})}
	if meta.has("互斥"): data["互斥"] = meta["互斥"]
	for id in profile.traits:
		var r = {"技能":id}
		if profile.get("custom_traits",{}).has(id): r["自定"] = profile.custom_traits[id]
		if meta.get("技能",{}).has(id): r["特性"] = meta["技能"][id]
		data["规律"]["技能_"+id] = r
	var tags = meta.get("响应",[])
	var rows = env.get("responses",[])
	for i in rows.size():
		var r = {"响应":rows[i]}
		if tags and tags[i]: r["特性"] = tags[i]
		data["规律"]["响应"+str(i+1)] = r
	return data.duplicate(true)


static func plan(profile):
	var meta = profile.get("组合",{})
	if not R._shape(meta,[],["特性","归属","技能","响应","互斥"]) or not meta.get("特性",{}) is Dictionary or not meta.get("技能",{}) is Dictionary:
		return R._fail("种族特性组合无效")
	var tags = meta.get("响应",[])
	if not tags is Array or (tags and tags.size()!=profile.get("habitat",{}).get("responses",[]).size()):
		return R._fail("响应规律归属无效")
	for id in tags:
		if not id is String: return R._fail("响应规律归属无效")
	for k in meta.get("技能",{}):
		if k not in profile.traits or not meta["特性"].has(meta["技能"][k]): return R._fail("技能所属特性不存在")
	return Traits.compose("species",flat(profile))


static func skills(profile):
	if not profile.has("组合"): return profile.traits
	var p = plan(profile)
	if not p.ok: return []
	var tags = profile["组合"].get("技能",{})
	return profile.traits.filter(func(id):return p.active.get(tags.get(id,""),true))


static func environment(profile):
	var out = profile.get("habitat",{}).duplicate(true)
	if not profile.has("组合"): return out
	var p = plan(profile)
	if not p.ok: return {}
	var tags = profile["组合"].get("响应",[])
	if tags:
		var rows = out.responses
		out.responses = []
		for i in rows.size():
			if p.active.get(tags[i],true): out.responses.append(rows[i])
	return out


# 保留对耐受、资源和履历的既有设定。去掉最后一个组合时，恢复旧格式和编号。
static func unpack(profile,data):
	var out = profile.duplicate(true)
	var env = out.get("habitat",{})
	var meta = {"特性":data["特性"],"归属":data.get("归属",{}),"技能":{},"响应":[]}
	if data.has("互斥"): meta["互斥"] = data["互斥"]
	out.traits = []
	out.erase("custom_traits")
	out.erase("组合")
	env.erase("responses")
	if data["属性"]: env.attributes = data["属性"]
	else: env.erase("attributes")
	for k in data["规律"]:
		var row = data["规律"][k]
		var tag = row.get("特性","")
		if R._shape(row,["技能"],["特性","自定"]) and row["技能"] is String and k=="技能_"+row["技能"]:
			var id = row["技能"]
			out.traits.append(id)
			if row.has("自定"): out.get_or_add("custom_traits",{})[id] = row["自定"]
			if tag: meta["技能"][id] = tag
		elif R._shape(row,["响应"],["特性"]):
			env.get_or_add("responses",[]).append(row["响应"])
			meta["响应"].append(tag)
		else: return R._fail("种族特性含未知规律")
	if env: out.habitat = env
	else: out.erase("habitat")
	if meta["特性"]: out["组合"] = meta
	return {"ok":true,"data":out.duplicate(true)}
