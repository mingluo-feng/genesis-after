extends "res://tests/workshop.gd"


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	menu.tools["基础地块"].pressed.emit()
	var studio = menu.tile_studio
	studio._load(0)
	studio.title.text = "雨季森林"
	studio._page(studio.properties)
	studio._add_field("木材",20)
	studio._add_field("石料",5)
	studio._add_rule({"target":"木材","amount":3})
	var draft = studio.draft()
	var trial = studio.Types.trial(draft,10)
	var form = studio.features
	form.ask_package()
	form.package_title.text = "林木再生"
	form.package_fields.select(0)
	form._package()
	assert(form.items.size()==1 and studio.fields.size()==1,form.package_hint.text)
	assert(studio._test(),studio.report.text)
	assert(studio.Types.trial(studio.draft(),10).rows==trial.rows)
	form._toggle(false)
	assert(studio.Types.trial(studio.draft(),1).rows[1]["图_木材"]==20)
	form._toggle(true)
	form._convert()
	assert(form.items[0].format==form.Features.LOCAL)
	assert(studio.Types.trial(studio.draft(),10).rows==trial.rows)
	form._convert()
	form._ask_save(true,true)
	form.save_name.text = "灵气"
	form._save_preset()
	form.new_field.text = "浓度"
	form._new_field(true)
	form._new_rule()
	form._dependency("木材")
	form._operation(2,0,["灵气","木材"])
	assert(form.items[1].rules[0].source=="木材")
	form._operation(0,0,["灵气","木材"])
	form.items[1].rules[0].amount = "A.木材"
	form._show(0)
	form._remove()
	assert(form.items.size()==2 and "木材" in form.hint.text)
	assert(studio._test(),studio.report.text)
	form.picker.select(1)
	form._add()
	assert(studio._test(),studio.report.text)
	studio._page(studio.properties)
	await _shot("trait-sources")
	form._show(1)
	studio._page(form)
	await _shot("trait-local")
	form._convert()
	var copy = studio.draft()
	form.saving = true
	form._path("user://local.json")
	form._remove()
	form.saving = false
	form._path("user://local.json")
	form._move(-1)
	assert(JSON.parse_string(JSON.stringify(studio.draft()))==JSON.parse_string(JSON.stringify(copy)))
	assert(studio._test(),studio.report.text)
	print("TILE TRAITS UI PASS")
	quit()
