class_name TradeTab
extends HubTab
## Build a trade by clicking players and picks on both sides, then see what the other team says.

var _offer: TradeOffer
var _partner: OptionButton
var _hero: TeamHero
var _partner_note: Label
var _tables: Array[StatTable] = []
var _piles: Array[VBoxContainer] = []
var _room: Array[Label] = []
var _reply: Label
var _buttons: Array[Button] = []


func _ready() -> void:
	_hero = TeamHero.make(self, 104, 22, 8)
	_hero.crest_spots = [0.4, 0.94]
	var top := UiKit.row(_hero.body, 40)
	var ours := UiKit.column(top, 0)
	ours.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(ours, "Trade between", Color(1, 1, 1, 0.85))
	UiKit.big_name(ours, league.user_team.name, func() -> void: team_opened.emit(league.user_team), 38)
	var theirs := UiKit.column(top, 2)
	theirs.alignment = BoxContainer.ALIGNMENT_CENTER
	_partner = _team_choice(theirs, func(_index: int) -> void: _start_over(), true)
	_partner.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_partner.custom_minimum_size.x = 320
	_partner.add_theme_font_override("font", UiKit.head_font)
	_partner.add_theme_font_size_override("font_size", UiKit.HEADING)
	_partner_note = UiKit.paragraph(theirs, "", UiKit.BODY, Color.WHITE)
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in 2:
		_build_side(UiKit.column(halves), side)
	var actions := UiKit.row(UiKit.panel(self), 8)
	_reply = UiKit.paragraph(actions, "", UiKit.BODY, UiKit.MUTED)
	_reply.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reply.custom_minimum_size.y = 40
	_buttons = [
		UiKit.button(actions, "Start over", _start_over),
		UiKit.button(actions, "What would it take?", _on_ask),
		UiKit.main_button(actions, "Propose trade", _on_propose),
	]
	for button in _buttons:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_offer = TradeOffer.new(league.user_team, _partner.get_selected_metadata())


func _build_side(column: VBoxContainer, side: int) -> void:
	var table := _table(column, [
		StatTable.col("", 28, {"fixed": true}), StatTable.col("Player or pick", 130, {"left": true, "grow": 1.0}), StatTable.col("Pos", 40, {"left": true}), StatTable.col("Age", 40),
		StatTable.col("OVR", 48, {"kind": "rating", "tip": "Overall"}), StatTable.col("POT", 56, {"tip": "Potential: what the scouts expect him to become"}), SenseRows.column(),
		StatTable.col("Salary", 74, {"kind": "money"}), StatTable.col("Years", 48, {"tip": "Years left on his contract"}), StatTable.col("", 32, {"fixed": true, "left": true, "tip": "Opens the player's page"})])
	table.row_chosen.connect(_toggle.bind(side))
	_tables.append(table)
	var box := UiKit.panel(column)
	var heading := UiKit.panel_title(box, "You give" if side == 0 else "You get")
	_room.append(UiKit.label(heading, "", UiKit.TINY, UiKit.MUTED))
	var pile := UiKit.scroll(box)
	pile.add_theme_constant_override("separation", 3)
	(pile.get_parent() as Control).custom_minimum_size.y = 96
	_piles.append(pile)


## Puts a player into the trade, switching to his team if he isn't the user's.
func add_player(player: Player) -> void:
	var team := league.team_of(player)
	if team != league.user_team and team != _offer.teams[1]:
		_choose_team(_partner, team)
		_start_over()
	var side := 0 if team == league.user_team else 1
	if not player in _offer.assets[side]:
		_offer.assets[side].append(player)
	refresh()
	_tables[side].choose(player)


func _start_over() -> void:
	_offer = TradeOffer.new(league.user_team, _partner.get_selected_metadata())
	_reply.text = ""
	refresh()


func refresh() -> void:
	# Players may have moved since the last look.
	for side in 2:
		_offer.assets[side].assign(_offer.assets[side].filter(func(asset: Variant) -> bool:
			return asset in Trades.tradeable_assets(league, _offer.teams[side])))
	var closed := Trades.closed_reason(league)
	var partner := _offer.teams[1]
	_hero.show_teams([league.user_team, partner], league.user_team)
	_partner_note.text = "%s Record %s." % [
		{"contending": "They want to win now.", "steady": "They're neither contending nor rebuilding.", "rebuilding": "They're rebuilding and want youth and picks."}[partner.direction], partner.record_text()]
	for button in _buttons:
		button.disabled = closed != ""
	if closed != "":
		_say(closed, UiKit.WARNING)
	elif _reply.text == "":
		_say("Click players and picks on both sides to build a trade.", UiKit.MUTED)
	for side in 2:
		_fill(side)
		_fill_pile(side)


func _fill(side: int) -> void:
	var team := _offer.teams[side]
	var rows: Array[StatTable.Row] = [StatTable.heading(("Your players" if side == 0 else "%s players" % team.name).to_upper())]
	for position in Player.POSITIONS:
		for player in Team.sorted_at(team.everyone(), position):
			var entry := StatTable.row([
				_tick(player, side), {"text": player.full_name(), "sort": player.last_name, "player": player}, player.position, player.age, player.overall(), StatTable.potential(player), SenseRows.cell(player),
				player.salary, player.contract_years, {"icon": Icons.of("open", 18), "link": player, "tip": "Open %s's page" % player.full_name()}], player, player in _offer.assets[side])
			if Trades.untradeable_reason(league, player) != "":
				entry.dimmed = true
				entry.cells[1]["note"] = "can't be traded"
				entry.cells[1]["tip"] = Trades.untradeable_reason(league, player)
			rows.append(entry)
	rows.append(StatTable.heading("DRAFT PICKS"))
	for pick in league.picks:
		if pick.owner == team:
			rows.append(StatTable.row([_tick(pick, side), pick.text()], pick, pick in _offer.assets[side]))
	_tables[side].set_rows(rows)


func _tick(asset: Variant, side: int) -> Variant:
	return {"icon": Icons.of("check", 18)} if asset in _offer.assets[side] else null


## What is in the trade so far, each with a button to take it out.
func _fill_pile(side: int) -> void:
	UiKit.clear(_piles[side])
	var team := _offer.teams[side]
	for asset: Variant in _offer.assets[side]:
		var row := UiKit.row(_piles[side], 8)
		if asset is Player:
			PortraitView.make(row, asset, team, 44)
			UiKit.headline(row, str(asset.overall()), UiKit.HEADING, UiKit.rating_color(asset.overall())).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_player_link(row, asset).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			UiKit.label(row, "%s, %s" % [asset.position, Contracts.deal_text(asset.salary, asset.contract_years)], UiKit.SMALL, UiKit.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			UiKit.short_label(row, (asset as DraftPick).text(), UiKit.SMALL)
		var remove := UiKit.button(row, "Remove", _toggle.bind(asset, side))
		remove.add_theme_font_size_override("font_size", UiKit.SMALL)
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _offer.assets[side].is_empty():
		UiKit.label(_piles[side], "Nothing yet", UiKit.SMALL, UiKit.MUTED)
	_room[side].text = "%s cap space now" % UiKit.money(league.cap_space(team)) if int(league.rules["salary_cap"]) > 0 else ""


func _toggle(asset: Variant, side: int) -> void:
	if Trades.closed_reason(league) != "":
		return
	if asset is Player and Trades.untradeable_reason(league, asset) != "":
		_say(Trades.untradeable_reason(league, asset), UiKit.WARNING)
		return
	if asset in _offer.assets[side]:
		_offer.assets[side].erase(asset)
	else:
		_offer.assets[side].append(asset)
	_say("The %s will tell you what they think when you propose it." % _offer.teams[1].name, UiKit.MUTED)
	# The click is still being handled, so change the screen afterwards.
	refresh.call_deferred()


func _say(text: String, color: Color) -> void:
	_reply.text = text
	_reply.add_theme_color_override("font_color", color)


func _on_propose() -> void:
	var problem := Trades.rule_problem(league, _offer)
	if problem != "":
		_say(problem, UiKit.WARNING)
		return
	var answer := Trades.answer(league, _offer, _offer.teams[1])
	_say("%s: \"%s\"" % [_offer.teams[1].name, answer["reason"]], UiKit.GOOD if answer["accepted"] else UiKit.WARNING)
	if answer["accepted"]:
		UiKit.confirm(self, "They accept", "%s\n\nYou give: %s\nYou get: %s\n\nA trade can't be undone." % [answer["reason"], _offer.list_text(0), _offer.list_text(1)],
			"Make the trade", _on_confirmed)


func _on_confirmed() -> void:
	var partner := _offer.teams[1]
	Trades.complete(league, _offer)
	_start_over()
	changed.emit("The trade with the %s is done." % partner.name)


func _on_ask() -> void:
	if _offer.assets[1].is_empty():
		_say("First choose what you want from the %s." % _offer.teams[1].name, UiKit.WARNING)
		return
	if Trades.rule_problem(league, _offer) == "" and Trades.answer(league, _offer, _offer.teams[1])["accepted"]:
		_say("They would accept this already.", UiKit.GOOD)
		return
	var asset: Variant = Trades.what_would_it_take(league, _offer, _offer.teams[1])
	if asset == null:
		_say("%s: \"There is no single piece you could add that would do it.\"" % _offer.teams[1].name, UiKit.WARNING)
		return
	_offer.assets[0].append(asset)
	_say("%s: \"Add %s and we have a deal.\"" % [_offer.teams[1].name, Trades.asset_name(asset).replace("The ", "the ")], UiKit.GOOD)
	refresh()