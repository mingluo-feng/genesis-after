extends RefCounted
## 基准用的简短试稿。只读结构化事实，不能读取地图、正式稿、题目答案或未来年份。
## 每次重建一国一卷。按事件顺序续记，不修改已经写下的句子。

static func _line(row,text,refs):
	return {"year":row.year,"text":text,"refs":refs}


static func write(packet,interest):
	var book = []
	var attempts = {}
	var receipts = {}
	for r in packet.rows:
		var v = r.values
		if r.kind=="founded":
			book.append(_line(r,"初立，定都%s。"%r.place,[r.ref]))
		elif r.kind=="settlement":
			receipts[r.ref] = r
			if interest=="register" and v.people>0:
				book.append(_line(r,"第%d年末，在册%d人。"%[r.year,v.people],[r.ref]))
		elif r.kind=="expand" and interest=="territory":
			var previous = attempts.get_or_add(r.place,[])
			if not v.success:
				previous.append(r.ref)
				book.append(_line(r,"第%d年，向%s拓地未成。"%[r.year,r.place],[r.ref]))
			else:
				var line = "第%d年，取得%s。"%[r.year,r.place]
				if previous: line = "向%s拓地，前%d次未果，至第%d年始得。"%[r.place,previous.size(),r.year]
				book.append(_line(r,line,previous+[r.ref]))
				attempts.erase(r.place)
		elif r.kind=="retreat" and interest=="territory":
			book.append(_line(r,"第%d年，撤出%s。"%[r.year,r.place],[r.ref]))
			attempts.erase(r.place)
		elif r.kind=="feedback" and interest=="supply":
			if v.op not in ["减少属性","转移资源"] or v.actual<=0 or v.actual>=v.requested: continue
			var into = "，转为"+v.to if v.op=="转移资源" else ""
			var text = "第%d年，%s在%s申请支取%s%s，实取%s%s。"%[
				r.year,v.source,r.place,v.field,String.num(v.requested),String.num(v.actual),into]
			book.append(_line(r,text,[r.ref]))
		elif r.kind=="fall":
			var reason = "因「%s」"%v.law if v.cause=="civil_rule" and v.law else ""
			book.append(_line(r,"第%d年末，国家%s解体。"%[r.year,reason],[r.ref]))
			var receipt = receipts.get(v.receipt)
			if receipt and receipt.year==r.year and v.before!=null and v.before>0 and receipt.values.released==v.before:
				book.append(_line(r,"解体前在册的%d人转为无主地居民。"%v.before,[r.ref,v.receipt]))
			break
	return book
