class_name Rulebook
extends RefCounted
## Replacement for Inform rulebooks.
##
## The list _rules is always sorted in execution order. A rule
## returns true to end the run ("stop the action" or "rule
## succeeds"), otherwise false/nothing.
##
## Order:
##   add(name, fn, prio)      higher prio runs first; with equal prio the
##                            order of registration applies (stable, as in Inform)
##   add_before(anchor, ...)  directly before the rule "anchor"  (Inform: listed before)
##   add_after(anchor, ...)   directly after the rule "anchor" (Inform: listed after)
##   remove(name)             remove a rule                  (Inform: not listed in)
##
## Rule names are unique. If a name is registered again, the new rule replaces
## the old one (with a warning) so nothing runs twice.

var _rules: Array[Dictionary] = []   # {name, prio, fn}


func add(rule_name: String, fn: Callable, prio := 0) -> void:
	_drop_existing(rule_name)
	var at := _rules.size()
	for i in _rules.size():
		if _rules[i]["prio"] < prio:   # before the first rule with a lower prio
			at = i
			break
	_rules.insert(at, {"name": rule_name, "prio": prio, "fn": fn})


## Inserts the rule directly before "anchor". It inherits its prio so that later
## add() calls don't shift the order.
func add_before(anchor: String, rule_name: String, fn: Callable) -> void:
	_insert_relative(anchor, rule_name, fn, 0)


func add_after(anchor: String, rule_name: String, fn: Callable) -> void:
	_insert_relative(anchor, rule_name, fn, 1)


func remove(rule_name: String) -> bool:
	var i := _index_of(rule_name)
	if i == -1:
		return false
	_rules.remove_at(i)
	return true


func has_rule(rule_name: String) -> bool:
	return _index_of(rule_name) != -1


## Names in execution order, handy for debugging.
func rule_names() -> Array[String]:
	var out: Array[String] = []
	for r in _rules:
		out.append(r["name"])
	return out


func run(ctx: Dictionary) -> bool:
	for r in _rules:
		if r["fn"].call(ctx):
			return true
	return false


# ------------------------------------------------------------------ internal

func _index_of(rule_name: String) -> int:
	for i in _rules.size():
		if _rules[i]["name"] == rule_name:
			return i
	return -1


func _drop_existing(rule_name: String) -> void:
	if remove(rule_name):
		push_warning("Rulebook: rule '%s' was replaced." % rule_name)


func _insert_relative(anchor: String, rule_name: String, fn: Callable, offset: int) -> void:
	_drop_existing(rule_name)   # first, otherwise the anchor index shifts
	var i := _index_of(anchor)
	if i == -1:
		push_warning("Rulebook: anchor '%s' not found, '%s' is appended at the end." % [anchor, rule_name])
		_rules.append({"name": rule_name, "prio": 0, "fn": fn})
		return
	_rules.insert(i + offset, {"name": rule_name, "prio": _rules[i]["prio"], "fn": fn})
