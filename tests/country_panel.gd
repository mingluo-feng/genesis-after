extends "res://tests/workshop.gd"


func _press(button):
	for down in [true,false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = button.get_global_rect().get_center()
		e.pressed = down
		root.push_input(e,true)
	await process_frame


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var w = screen.sim
	assert(w.turn==19)
	var hud = screen.game_view
	var card = screen.country_panel
	var before = Records.fingerprint(w)
	screen.cards["tuomatou"][0].pressed.emit()
	await _shot("overview")
	assert(card.cover.texture and card.seal.texture==screen.map.seals.tuomatou)
	assert(card.page==0 and screen.trend.is_visible_in_tree())
	assert(card.values["领地"].text=="%d 区"%w.nations.tuomatou.land.size())
	await _press(card.tabs[1])
	await _shot("capital")
	assert("本地人口" in card.residents.get_parsed_text())
	assert(card.residents.is_visible_in_tree() and not screen.trend.is_visible_in_tree())
	await _press(card.tabs[2])
	await _shot("story")
	assert(screen.bio.is_visible_in_tree() and screen.bio.text)
	screen.cards["leviathan"][0].pressed.emit()
	assert(card.page==0 and card.title.text==w.nations.leviathan.name)
	assert(card.cover.texture==screen.menu.pack_picture(w.races.leviathan))
	root.size = Vector2i(980,640)
	await _shot("small")
	assert(screen.trend.get_global_rect().end.y<=screen.take_entry.global_position.y)
	assert(screen.get_global_rect().encloses(hud.details.get_global_rect()))
	assert(hud.details.get_global_rect().end.y<=hud.history_line.global_position.y)
	await _press(card.tabs[1])
	await _shot("small-capital")
	card._open_region()
	assert(hud.opened==hud.region_card and screen.selected==w.capital_site("leviathan"))
	screen._scrub(0)
	screen._country_clicked("tuomatou")
	await _shot("opening")
	assert(not screen.trend.visible and card.values["初始"].is_visible_in_tree())
	card._value("矿产",2857.195)
	assert(card.values["矿产"].tooltip_text.ends_with("2857.195"))
	await _press(screen.sector_button)
	assert(hud.dock.mode=="industry" and screen.sectors.is_visible_in_tree())
	assert(Records.fingerprint(w)==before)
	print("COUNTRY PANEL PASS")
	quit()
