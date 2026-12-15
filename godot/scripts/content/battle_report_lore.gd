class_name BattleReportLore
extends RefCounted

# ============================================================================
# 情报官军情与单场战报的确定性文案（只陈述引擎快照中的事实，不推断败因）
# ============================================================================

static func unit_name(key: String) -> String:
	var lore: Dictionary = WorldLore.UNIT_LORE.get(key, {})
	return str(lore.get("name", key))

static func _fmt_num(value) -> String:
	if typeof(value) == TYPE_INT:
		return str(value)
	var f := float(value)
	if absf(f - roundf(f)) < 0.05:
		return str(roundi(f))
	return "%.1f" % f

static func _fmt_signed(value: int) -> String:
	return "+%d" % value if value > 0 else str(value)

static func player_won(report: Dictionary) -> bool:
	var attacker: Dictionary = report.get("attacker", {})
	var attacker_player := bool(attacker.get("isPlayer", false))
	var attacker_won := bool(report.get("attackerWon", false))
	return attacker_won if attacker_player else not attacker_won

static func outcome_badge(report: Dictionary) -> Dictionary:
	var attacker: Dictionary = report.get("attacker", {})
	var attacker_player := bool(attacker.get("isPlayer", false))
	if str(report.get("kind", "battle")) == "occupation":
		if attacker_player:
			return {"text": "占领", "variant": "bronze"}
		return {"text": "失守", "variant": "rust"}
	if player_won(report):
		return {"text": "胜", "variant": "moss"}
	return {"text": "败", "variant": "rust"}

static func outcome_title(report: Dictionary) -> String:
	var hex_name := str(report.get("hexName", ""))
	var attacker: Dictionary = report.get("attacker", {})
	var attacker_player := bool(attacker.get("isPlayer", false))
	if str(report.get("kind", "battle")) == "occupation":
		return "占领 %s" % hex_name if attacker_player else "%s 失守（无抵抗占领）" % hex_name
	var attacker_won := bool(report.get("attackerWon", false))
	if attacker_player:
		return "攻占 %s" % hex_name if attacker_won else "进攻 %s 失利" % hex_name
	return "%s 失守" % hex_name if attacker_won else "守住了 %s" % hex_name

static func _player_defender_loss_phrase(defenders: Array) -> String:
	var parts: Array[String] = []
	var total := 0
	var destroyed := false
	var garrison := false
	for d_var in defenders:
		var d: Dictionary = d_var
		if not bool(d.get("isPlayer", false)):
			continue
		if str(d.get("type", "")) == "garrison":
			garrison = true
		else:
			total += int(d.get("lossTotal", 0))
			if bool(d.get("destroyed", false)):
				destroyed = true
	if total > 0 or (not garrison and defenders.any(func(x): return str((x as Dictionary).get("type", "")) == "legion")):
		parts.append("我方损失 %d 人%s" % [total, "，守军覆灭" if destroyed else ""])
	elif destroyed:
		parts.append("守军覆灭")
	if garrison:
		parts.append("本地守军溃散")
	if parts.is_empty():
		return ""
	return "、".join(parts) + "，"

static func summary_line(report: Dictionary) -> String:
	var hex_name := str(report.get("hexName", ""))
	var attacker: Dictionary = report.get("attacker", {})
	var attacker_player := bool(attacker.get("isPlayer", false))
	var attacker_won := bool(report.get("attackerWon", false))
	var a_name := str(attacker.get("legionName", ""))
	var a_owner := str(attacker.get("ownerName", ""))
	var a_loss := int(attacker.get("lossTotal", 0))
	var a_dead := not bool(attacker.get("survived", true)) and int(attacker.get("startSize", 0)) > 0
	var owner_before := str(report.get("ownerBeforeName", ""))
	var owner_after := str(report.get("ownerAfterName", ""))
	var defenders: Array = report.get("defenders", [])

	if str(report.get("kind", "battle")) == "occupation":
		if attacker_player:
			return "占领 %s｜%s无抵抗进驻，归属由%s转为%s。" % [hex_name, a_name, owner_before, owner_after]
		return "%s失守｜%s的%s无抵抗占领该地。" % [hex_name, a_owner, a_name]

	if attacker_player:
		if attacker_won:
			var loss_phrase := "损失 %d 人" % a_loss if a_loss > 0 else "未受损失"
			var garrison_only := defenders.size() == 1 and str((defenders[0] as Dictionary).get("type", "")) == "garrison"
			if garrison_only:
				return "%s进攻告捷｜%s%s，守军溃散，占领%s。" % [hex_name, a_name, loss_phrase, hex_name]
			return "%s进攻告捷｜%s%s，占领%s。" % [hex_name, a_name, loss_phrase, hex_name]
		var loss_txt := "损失 %d 人" % a_loss
		if a_dead:
			loss_txt += "，全军覆没"
		return "%s进攻失利｜%s%s，%s仍由守方控制。" % [hex_name, a_name, loss_txt, hex_name]

	if not attacker_won:
		var loss_txt := "损失 %d 人" % a_loss
		if a_dead:
			loss_txt += "，全军覆没"
		return "%s防守成功｜%s的%s%s，%s仍由我方控制。" % [hex_name, a_owner, a_name, loss_txt, hex_name]
	var mine := _player_defender_loss_phrase(defenders)
	return "%s失守｜%s%s落入%s之手。" % [hex_name, mine, hex_name, a_owner]

static func attacker_loss_line(report: Dictionary) -> String:
	var a: Dictionary = report.get("attacker", {})
	var start_size := int(a.get("startSize", 0))
	var loss_total := int(a.get("lossTotal", 0))
	var remain := maxi(0, start_size - loss_total)
	var lost_txt := "无人员损失" if loss_total == 0 else "损失 %d 人" % loss_total
	var status := ""
	if not bool(a.get("survived", true)) and start_size > 0:
		status = "，全军覆没"
	return "%s（%s）：%s（%d → %d 人%s）" % [
		str(a.get("legionName", "")),
		str(a.get("ownerName", "")),
		lost_txt,
		start_size,
		remain,
		status,
	]

static func defender_loss_lines(report: Dictionary) -> Array:
	var out: Array = []
	var defenders: Array = report.get("defenders", [])
	if defenders.is_empty():
		out.append("无守方（未遇抵抗）")
		return out
	for d_var in defenders:
		var d: Dictionary = d_var
		if str(d.get("type", "")) == "garrison":
			var status := "溃散" if bool(d.get("destroyed", false)) else "坚守"
			out.append("本地守军（%s）：%s，无野战编制，不计入伤亡" % [str(d.get("ownerName", "")), status])
			continue
		var start_size := int(d.get("startSize", 0))
		var loss_total := int(d.get("lossTotal", 0))
		var remain := maxi(0, start_size - loss_total)
		var lost_txt := "无人员损失" if loss_total == 0 else "损失 %d 人" % loss_total
		var status := "，守住阵地"
		if bool(d.get("destroyed", false)):
			status = "，覆灭"
		elif bool(d.get("retreated", false)):
			status = "，败退"
		out.append("%s（%s）：%s（%d → %d 人%s）" % [
			str(d.get("legionName", "")),
			str(d.get("ownerName", "")),
			lost_txt,
			start_size,
			remain,
			status,
		])
	return out

static func ownership_line(report: Dictionary) -> String:
	var hex_name := str(report.get("hexName", ""))
	var after_name := str(report.get("ownerAfterName", ""))
	if bool(report.get("occupied", false)):
		return "%s：%s → %s" % [hex_name, str(report.get("ownerBeforeName", "")), after_name]
	return "%s：仍由%s控制（未易手）" % [hex_name, after_name]

static func unit_loss_text(entry: Dictionary) -> String:
	var losses: Dictionary = entry.get("losses", {})
	var parts: Array[String] = []
	var total := 0
	for key in GameConstants.UNIT_TYPES:
		var n := int(losses.get(key, 0))
		if n > 0:
			parts.append("%s %d" % [unit_name(str(key)), n])
			total += n
	if parts.is_empty():
		return "无人员损失"
	return "%s（合计 %d）" % [" · ".join(parts), total]

static func morale_text(entry: Dictionary) -> String:
	if str(entry.get("type", "")) == "garrison":
		return "—（本地守军无士气记录）"
	var before := int(entry.get("moraleBefore", 0))
	var after := int(entry.get("moraleAfter", 0))
	return "%d → %d（%s）" % [before, after, _fmt_signed(after - before)]

static func modifier_lines(engagement: Dictionary) -> Array:
	var out: Array = []
	var mods: Array = engagement.get("modifiers", [])
	if mods.is_empty():
		out.append("无额外防御修正")
		return out
	for m_var in mods:
		var m: Dictionary = m_var
		var value: Variant = m.get("value", 0)
		match str(m.get("key", "")):
			"terrain":
				var terrain_key := str(m.get("terrain", ""))
				var label := str(WorldLore.TERRAIN_LABELS.get(terrain_key, terrain_key))
				out.append("地形·%s：守方防御 +%s" % [label, _fmt_num(value)])
			"fortress":
				out.append("要塞工事：守方防御 +%s" % _fmt_num(value))
			"localDefense":
				out.append("本地防御：守方防御 +%s" % _fmt_num(value))
			"garrison":
				out.append("地块守备：守方防御 +%s" % _fmt_num(value))
			"arcaneWard":
				out.append("秘法审判：守军获得法抗护盾 ×%s" % _fmt_num(value))
			_:
				out.append("%s：%s" % [str(m.get("key", "")), _fmt_num(value)])
	return out

static func engagement_heading(engagement: Dictionary, index: int) -> String:
	return "第 %d 次交锋 · 对 %s（%s）" % [
		index + 1,
		str(engagement.get("defenderName", "")),
		"本地守军" if str(engagement.get("defenderType", "")) == "garrison" else "野战军团",
	]
