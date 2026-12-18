extends RefCounted
## 只接受数字、A/B 属性、只读的参考种族 R、时间 T 、四则运算和白名单中的数值函数。
const ARITY = {"min":2,"max":2,"round":1,"floor":1,"ceil":1,"sqrt":1,"abs":1}
const ORDER = {"+":1,"-":1,"*":2,"/":2,"neg":3,"(":0}
const IDENT = "[a-zA-Z_一-鿿][a-zA-Z_0-9一-鿿]*"


static func references():
	return RegEx.create_from_string("[ABR]\\." + IDENT)


static func rename(text,old,title):
	var result = text
	var refs = references().search_all(text)
	refs.reverse()
	for token in refs:
		if token.get_string().substr(2) == old:
			var prefix = result.left(token.get_start())
			result = prefix + ("0" if title==null else token.get_string().left(2)+title) + result.substr(token.get_end())
	return result


# 中缀式编译为后缀式，字段在编译时解析。空数组表示语法错误。
static func compile(text,fields):
	if not text is String or text.length() > 240: return []
	var pattern = RegEx.create_from_string("[ABRT]\\."+IDENT+"|[0-9]+(?:\\.[0-9]+)?|[a-z]+|\\S")
	var code = []
	var ops = []
	var operand = true
	var calls = []
	var pending = ""
	for token in pattern.search_all(text):
		var s = token.get_string()
		if pending and s!="(": return []
		if ARITY.has(s):
			if not operand: return []
			pending = s
		elif s == "(":
			if not operand: return []
			ops.append(s)
			calls.append([pending,1])
			pending = ""
		elif s in [")",","]:
			if operand: return []
			while ops and ops.back() != "(": code.append(ops.pop_back())
			if not ops: return []
			if s==",":
				if not calls.back()[0]: return []
				calls.back()[1]+=1
				operand = true
				continue
			ops.pop_back()
			var call = calls.pop_back()
			if call[0]:
				if call[1]!=ARITY[call[0]]: return []
				code.append(call[0])
		elif s in ["+","-","*","/"]:
			if operand:
				if s != "-": return []
				ops.append("neg")
				continue
			while ops and ORDER[ops.back()] >= ORDER[s]: code.append(ops.pop_back())
			ops.append(s)
			operand = true
		else:
			if not operand: return []
			if fields.has(s):
				code.append([s[0],s.substr(2)])
			elif s.is_valid_float() and is_finite(s.to_float()):
				code.append(s.to_float())
			else:
				return []
			operand = false
	if operand or "(" in ops: return []
	while ops: code.append(ops.pop_back())
	return code


static func calc(code,scope):
	var stack = []
	for item in code:
		if item is float:
			stack.append(item)
		elif item is Array:
			stack.append(float(scope[item[0]].get(item[1],0)))
		elif item == "neg":
			stack.append(-stack.pop_back())
		elif item=="sqrt": stack.append(sqrt(stack.pop_back()))
		elif item=="ceil": stack.append(ceilf(stack.pop_back()))
		elif item=="floor": stack.append(floorf(stack.pop_back()))
		elif item=="round": stack.append(roundf(stack.pop_back()))
		elif item=="abs": stack.append(absf(stack.pop_back()))
		else:
			var y = stack.pop_back()
			var x = stack.pop_back()
			match item:
				"min": stack.append(minf(x,y))
				"max": stack.append(maxf(x,y))
				"+": stack.append(x+y)
				"-": stack.append(x-y)
				"*": stack.append(x*y)
				"/":
					if y == 0: return NAN
					stack.append(x/y)
		if not is_finite(stack.back()): return NAN
	return stack[0]
