extends RefCounted
## Validador JSON Schema 2020-12 mínimo (subconjunto usado por los schemas R2):
## type, const, enum, required, properties, additionalProperties, items,
## minItems, maxItems, minimum, maximum, minLength, pattern.
## Suficiente para validar los datasets del content pack sin dependencias.


func validate(data: Variant, schema: Variant) -> Array:
	var errors: Array = []
	if typeof(schema) != TYPE_DICTIONARY:
		errors.append("$: schema inválido")
		return errors
	_validate(data, schema, "$", errors)
	return errors


func _deep_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in range(aa.size()):
			if not _deep_equal(aa[i], bb[i]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k) or not _deep_equal(da[k], db[k]):
				return false
		return true
	return a == b


func _validate(value: Variant, schema: Dictionary, path: String, errors: Array) -> void:
	if schema.has("const"):
		if not _deep_equal(value, schema["const"]):
			errors.append("%s: se esperaba const %s y se obtuvo %s" % [path, str(schema["const"]), str(value)])
		return
	if schema.has("enum"):
		var matched: bool = false
		for option in (schema["enum"] as Array):
			if _deep_equal(value, option):
				matched = true
				break
		if not matched:
			errors.append("%s: valor %s fuera del enum" % [path, str(value)])
		return
	var schema_type: String = str(schema.get("type", ""))
	if schema_type == "" and (schema.has("properties") or schema.has("required") or schema.has("additionalProperties")):
		schema_type = "object"
	if schema_type == "object":
		if typeof(value) != TYPE_DICTIONARY:
			errors.append("%s: se esperaba objeto" % path)
			return
		var obj: Dictionary = value
		for key in schema.get("required", []):
			if not obj.has(str(key)):
				errors.append("%s: falta required '%s'" % [path, str(key)])
		var props: Dictionary = schema.get("properties", {})
		for key in props.keys():
			if obj.has(key):
				_validate(obj[key], props[key], "%s.%s" % [path, str(key)], errors)
		if schema.has("additionalProperties"):
			var additional: Variant = schema["additionalProperties"]
			if typeof(additional) == TYPE_BOOL and not bool(additional):
				for key in obj.keys():
					if not props.has(key):
						errors.append("%s: propiedad adicional no permitida '%s'" % [path, str(key)])
			elif typeof(additional) == TYPE_DICTIONARY:
				for key in obj.keys():
					if not props.has(key):
						_validate(obj[key], additional, "%s.%s" % [path, str(key)], errors)
		return
	if schema_type == "array":
		if typeof(value) != TYPE_ARRAY:
			errors.append("%s: se esperaba array" % path)
			return
		var arr: Array = value
		if schema.has("minItems") and arr.size() < int(schema["minItems"]):
			errors.append("%s: mínimo %d elementos (hay %d)" % [path, int(schema["minItems"]), arr.size()])
		if schema.has("maxItems") and arr.size() > int(schema["maxItems"]):
			errors.append("%s: máximo %d elementos (hay %d)" % [path, int(schema["maxItems"]), arr.size()])
		if schema.has("items"):
			for i in range(arr.size()):
				_validate(arr[i], schema["items"], "%s[%d]" % [path, i], errors)
		return
	if schema_type == "string":
		if typeof(value) != TYPE_STRING:
			errors.append("%s: se esperaba string" % path)
			return
		var s: String = value
		if schema.has("minLength") and s.length() < int(schema["minLength"]):
			errors.append("%s: longitud mínima %d" % [path, int(schema["minLength"])])
		if schema.has("pattern"):
			var re: RegEx = RegEx.new()
			re.compile(str(schema["pattern"]))
			if re.search(s) == null:
				errors.append("%s: no cumple patrón %s" % [path, str(schema["pattern"])])
		return
	if schema_type in ["integer", "number"]:
		var is_int_type: bool = schema_type == "integer"
		var numeric: bool = typeof(value) in [TYPE_INT, TYPE_FLOAT]
		if not numeric:
			errors.append("%s: se esperaba número" % path)
			return
		if is_int_type and not is_equal_approx(float(value), roundf(float(value))):
			errors.append("%s: se esperaba entero (se obtuvo %s)" % [path, str(value)])
		if schema.has("minimum") and float(value) < float(schema["minimum"]):
			errors.append("%s: mínimo %s (se obtuvo %s)" % [path, str(schema["minimum"]), str(value)])
		if schema.has("maximum") and float(value) > float(schema["maximum"]):
			errors.append("%s: máximo %s (se obtuvo %s)" % [path, str(schema["maximum"]), str(value)])
		return
	if schema_type == "boolean":
		if typeof(value) != TYPE_BOOL:
			errors.append("%s: se esperaba booleano" % path)
		return
