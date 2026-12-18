extends VBoxContainer
## 国家编辑器内的特性草稿。确认后才写回当前国家，沿用国家模板和种族资料。
const Fields = preload("res://game/editors/species/behavior_fields.gd")
var form = Fields.new()
var editor
var notice
var warning = ConfirmationDialog.new()
var acknowledged = false
var sources = OptionButton.new()
var base_editor = preload("res://game/editors/entities/editor.gd").new()


func build(owner_editor):
	editor = owner_editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",16)
	var row = HBoxContainer.new()
	add_child(row)
	sources.size_flags_horizontal = SIZE_EXPAND_FILL
	sources.fit_to_longest_item = false
	Fields.UI.picker(sources)
	row.add_child(sources)
	Fields.UI.action(row,"套用实体",_reuse,120)
	Fields.UI.action(row,"实体基底",edit_base,120)
	Fields.UI.action(row,"地块影响",edit_feedback,120)
	add_child(form)
	form.build()
	form.fields.landless.toggled.connect(_landless_changed)
	add_child(warning)
	Fields.UI.dialog(warning,22)
	warning.title = "添加特殊国家技能「无国土」"
	warning.dialog_text = "没有国土就没有地方安置常住居民。\n如果结算时全国人口为零，国家可能在开局时灭亡。\n\n仍要添加「无国土」吗？"
	warning.ok_button_text = "仍然添加"
	warning.cancel_button_text = "取消"
	warning.confirmed.connect(func():
		acknowledged = true
		form.fields.landless.set_pressed_no_signal(true))
	var foot = editor.host._box(self)
	notice = editor.host._label(foot,"",17,"text_dim",true)
	editor.add_child(base_editor)
	Fields.UI.action(foot,"取消",close,96)
	Fields.UI.action(foot,"确认使用",apply,120)
	hide()


func open():
	editor.country_body.hide()
	editor.country_foot.hide()
	editor.heading.text = "国家编辑器　/　国家特性"
	show()
	sources.clear()
	sources.add_item("独立示例 · 流萤与萤光")
	sources.set_item_metadata(0,Fields.Rules.fireflies())
	for other in editor.roster.values():
		if not editor.Packs.has_entities(other): continue
		var data = Fields.Rules.definition(other.entity_rules)
		sources.add_item("复制自 · "+other.name)
		sources.set_item_metadata(sources.item_count-1,data)
	var p = editor._pack()
	form.set_residents(editor.species_profiles)
	form.read(Fields.Rules.from_country(p) if p.has("entity_rules") else {})
	acknowledged = form.fields.landless.button_pressed and not _independent()
	notice.text = "「无国土」只影响占地。人口按实际居民或遗留物统计。"


func _reuse():
	var current = form.draft()
	var source = sources.get_selected_metadata()
	if current.get("deposit",{}).get("population") and not source.has("deposit"):
		notice.text = "本国以遗留物计人口。请先调整人口设置，或选择带遗留物的实体。"
		return
	var component = Fields.Rules.attach(current,source)
	var p = editor._pack()
	p.entity_rules = component
	if not p.name: p.name = "未命名"
	var pack = Fields.Rules.from_country(p)
	form.entity_warning.ask(Fields.Rules.entity_trait(pack),func():
		form.read(pack)
		notice.text = "已替换活动、遗留物及实体基底。原国家技能和人口口径保留。")


func _independent():
	return Fields.Rules.independent_start(form.draft(),int(editor.stats.pop.value))


func _landless_changed(on):
	acknowledged = false
	if not on or _independent(): return
	form.fields.landless.set_pressed_no_signal(false)
	warning.popup_centered()
	warning.get_cancel_button().grab_focus()


func edit_feedback():
	if not form._on("body") and not form._on("deposit"):
		notice.text = "请先添加地区遗留物或活动实体。"
		return
	editor.feedback_editor.edit("实体",form.feedback,func(rows):
		form.feedback = rows
		notice.text = "实体地块影响已设为 %d 条，确认后写入国家草稿。" % rows.size())


func edit_base():
	var component = form.draft()
	if not component.has("deposit") and not Fields.Rules.entity_trait({"country":component}):
		notice.text = "请先添加地区遗留物或活动实体。"
		return
	var p = editor._pack()
	p.entity_rules = component
	if not p.name: p.name = "未命名"
	var pack = Fields.Rules.from_country(p)
	var issue = Fields.Rules.problem(pack)
	if issue:
		notice.text = issue
		return
	base_editor.edit(self,pack)


func close():
	if base_editor.visible:
		base_editor.cancel()
		return
	hide()
	editor.country_body.show()
	editor.country_foot.show()
	editor.heading.text = "编辑国家" if editor.source_id else "新建国家"


func apply():
	var component = form.draft()
	if form.fields.landless.button_pressed and not acknowledged and not _independent():
		_landless_changed(true)
		return
	if component.get("deposit",{}).get("population") and not form.fields.landless.button_pressed:
		notice.text = "按遗留物计人口需添加「无国土」，建都国家使用常住人口。"
		return
	if component:
		var p = editor._pack()
		p.entity_rules = component
		if not p.name: p.name = "未命名"
		var issue = Fields.Rules.problem(Fields.Rules.from_country(p))
		if issue:
			notice.text = issue
			return
	editor._set_entity_rules(component)
	close()
	editor._preview()
