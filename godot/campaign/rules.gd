extends RefCounted

const WorldLocale = preload("res://integration/loc.gd")

static func satisfied(game: Node, data: Dictionary, held: Dictionary) -> bool:
	if not game.flags_satisfied(data.get("requires", [])): return false
	for id in data.get("requires_not", []):
		if bool(game.flags.get(str(id), false)): return false
	for id in data.get("requires_held", []):
		if not bool(held.get(str(id), false)): return false
	return true

static func gate_open(game: Node, data: Dictionary, held: Dictionary) -> bool:
	if data.get("requires",[]).is_empty() and data.get("requires_not",[]).is_empty() and data.get("requires_held",[]).is_empty(): return false
	return satisfied(game,data,held)

static func hazard_active(data: Dictionary, elapsed: float) -> bool:
	var period: float = float(data.get("period",0))
	if period <= 0: return true
	return fposmod(elapsed+float(data.get("phase",0)),period) < float(data.get("on",period*0.5))

static func hazard_remaining(data: Dictionary, elapsed: float) -> float:
	var period: float = float(data.get("period",0))
	if period<=0: return INF
	var phase: float = fposmod(elapsed+float(data.get("phase",0)),period)
	var on: float = float(data.get("on",period*0.5))
	return on-phase if phase<on else period-phase

static func missing_description(game: Node, data: Dictionary, held: Dictionary, translate: bool = true) -> String:
	var english := translate and WorldLocale.is_en()
	var hints: Array = []
	var count: int = 0
	for id in data.get("requires",[]):
		if not bool(game.flags.get(str(id),false)): count+=1
	if count > 0:
		var pattern := "还有 %d 处签章未接通"
		if english:
			pattern = "%d stamp connection missing" if count == 1 else "%d stamp connections missing"
		hints.append(pattern % count)
	for id in data.get("requires_not",[]):
		if bool(game.flags.get(str(id),false)):
			hints.append(WorldLocale.t("把切换杆拨回初始支路") if english else "把切换杆拨回初始支路")
			break
	for id in data.get("requires_held",[]):
		if not bool(held.get(str(id),false)):
			hints.append(WorldLocale.t("先把肉身停在对应工位") if english else "先把肉身停在对应工位")
			break
	return (" · " if english else "；").join(hints)
