extends "res://text_core/records/writing.gd"
## 只改本篇的试写副本。国史口吻依人口分配，单句保留实际参与者与原始出处。
var choice = 0
var leads = {}
var target = 0


func options():
	var items = ["混写 · 按实际参与者" if annual else "混写 · 按年末人口"]
	for c in candidates:
		items.append("单句 · "+c.title)
	return items


func voices():
	var result = {}
	if choice==0:
		for slot in plan:
			if slot.trait: result[slot.species] = names[slot.species]+" · "+slot.title
	for c in _choices(choice-1): result[c.species] = c.title
	return result


func draft(index=-1):
	if not leads: return super.draft(index)
	var lines = _choices(index).duplicate(true)
	var slots = plan.duplicate(true) if index<0 else []
	for slot in slots:
		if not slot.trait or not leads.has(slot.species): continue
		var lead = leads[slot.species]
		slot.text = lead+slot.text
		slot.mark = lead
		if slot.has("pen_text"): slot.pen_text = lead+slot.pen_text
	for c in lines:
		c.line = leads.get(c.species,"")+c.line
	return Manuscript.revise(neutral,lines,slots)


func reset():
	choice = 0
	target = 0
	leads.clear()
