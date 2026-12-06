extends CanvasLayer

const Modes = preload("res://scripts/modes.gd")
const Meta = preload("res://scripts/meta.gd")
## Below this height the hero spotlight hides its contents.
const SPOTLIGHT_MIN_H := 240.0
## Below this height the spotlight drops the weapon summary line.
const SPOTLIGHT_FULL_H := 380.0

var root: Control
var tap_button: Button
var node_pick = ""
var weapon_pick = ""

func _ready() -> void:
	layer = 30
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	Game.phase_changed.connect(func(): call_deferred("refresh"))
	if IAPService != null:
		IAPService.store_changed.connect(func():
			if Game.phase == Game.Phase.SHOP:
				_defer_refresh()
		)
		IAPService.purchase_result.connect(func(_pid, _ok, _msg):
			if Game.phase == Game.Phase.SHOP:
				_defer_refresh()
		)
	if AdsService != null:
		AdsService.reward_result.connect(func(_ok, _msg):
			if Game.phase == Game.Phase.DEAD or Game.phase == Game.Phase.VICTORY:
				_defer_refresh()
		)
	if AuthService != null:
		AuthService.auth_changed.connect(func():
			if Game.phase == Game.Phase.ACCOUNT or Game.phase == Game.Phase.SETTINGS or Game.phase == Game.Phase.TITLE:
				_defer_refresh()
		)
	call_deferred("refresh")

func tick(dt: float) -> void:
	if tap_button != null and is_instance_valid(tap_button):
		tap_button.modulate.a = 0.84 + 0.16 * sin(Game.clock * 3.2)
	if Game.phase == Game.Phase.DRAFT:
		_animate_draft(dt)
	_flash()

## Short white flash when a draft opens. Drawn above everything, never blocks input.
func _flash() -> void:
	if flash_rect == null:
		flash_rect = ColorRect.new()
		flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var top = CanvasLayer.new()
		top.layer = 40
		add_child(top)
		top.add_child(flash_rect)
	var a = clampf(Game.draft_flash / 0.22, 0.0, 1.0)
	flash_rect.color = Color(1.0, 0.95, 0.85, 0.35 * a * a)
	flash_rect.visible = a > 0.0

func refresh() -> void:
	if root == null:
		return
	for c in root.get_children():
		root.remove_child(c)
		c.free()
	tap_button = null
	draft_margin = null
	draft_cards = []
	if Game.suspended and Game.phase == Game.Phase.PLAY:
		_paused()
		return
	match Game.phase:
		Game.Phase.TITLE:
			_title()
		Game.Phase.TREE:
			_tree()
		Game.Phase.SETTINGS:
			_settings()
		Game.Phase.WEAPONS:
			_weapons()
		Game.Phase.SHOP:
			_shop()
		Game.Phase.STAGES:
			_stages()
		Game.Phase.GEAR:
			_gear()
		Game.Phase.HEROES:
			_heroes()
		Game.Phase.MODES:
			_modes()
		Game.Phase.JOURNAL:
			_journal()
		Game.Phase.SHRINE:
			_shrine()
		Game.Phase.ACCOUNT:
			_account()
		Game.Phase.DRAFT:
			_draft()
		Game.Phase.REPLACE:
			_replace()
		Game.Phase.DEAD, Game.Phase.VICTORY:
			_end()
		_:
			pass

func _title() -> void:
	root.add_child(_dim(0.5))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var safe = Game.safe_insets
	margin.add_theme_constant_override("margin_left", int(max(42.0, safe.x)))
	margin.add_theme_constant_override("margin_right", int(max(42.0, safe.z)))
	margin.add_theme_constant_override("margin_top", int(max(110.0, safe.y + 60.0)))
	margin.add_theme_constant_override("margin_bottom", int(max(48.0, safe.w + 24.0)))
	root.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(box)
	var title = _label("ASH", 128, Color("fee761"), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("shadow_offset_y", 12)
	title.add_theme_color_override("font_shadow_color", Color("a32e2b"))
	box.add_child(title)
	var title2 = _label("CIRCUIT", 96, Palette.ASH, true)
	title2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title2.add_theme_constant_override("shadow_offset_y", 12)
	title2.add_theme_color_override("font_shadow_color", Color("3f2631"))
	box.add_child(title2)
	# The chosen title, earned from feats and days played.
	var worn_title = str(Meta.data().get("title", ""))
	if worn_title != "":
		var tl = _label(worn_title.to_upper(), 28, Palette.GOLD, true)
		tl.name = "WornTitle"
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(tl)
	box.add_child(_spacer(10))
	var portrait = _knight_view("idle", 2) if Game.hero_id() == "knight" else _hero_view(Game.hero_id(), 2)
	box.add_child(portrait)
	box.add_child(_spacer(6))
	var nxt = _next_stage()
	var stats = HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 48)
	for pair in [["STAGE", str(nxt)], ["ASH", str(int(SaveManager.data.ash))], ["BEST", str(int(SaveManager.data.best_score))]]:
		var col = VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var k = _label(pair[0], 24, Palette.ASH_DIM, true)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var v = _label(pair[1], 40, Palette.ASH, true)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(k)
		col.add_child(v)
		stats.add_child(col)
	box.add_child(stats)
	box.add_child(_spacer(8))
	var play = _button("PLAY", func():
		if (OS.has_feature("web") or OS.has_feature("mobile")) and AuthService != null and not AuthService.has_chosen_mode():
			pending_play_stage = nxt
			Game.open_account()
			return
		Game.begin_stage(nxt)
	)
	play.add_theme_font_size_override("font_size", 64)
	play.custom_minimum_size = Vector2(720, 156)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_primary(play)
	box.add_child(play)
	var hint = _label("Drag to move.  Flick to dash.", 28, Palette.ASH_DIM, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	box.add_child(_spacer(10))
	box.add_child(_link_row(["GEAR", "WEAPON", "TREE"], [
		func(): Game.open_gear(),
		func(): Game.open_weapons(),
		func(): Game.open_tree(),
	]))
	box.add_child(_link_row(["HERO", "STAGES", "SHOP", "ACCOUNT"], [
		func(): Game.open_heroes(),
		func(): Game.open_stages(),
		func(): Game.open_shop(),
		func(): Game.open_account(),
	]))
	box.add_child(_link_row(["MODES", "JOURNAL", "SHRINE", "SETTINGS"], [
		func(): Game.open_modes(),
		func(): Game.open_journal(),
		func(): Game.open_shrine(),
		func(): Game.open_settings(),
	]))
	box.add_child(_spacer(6))
	var mut_id = Game.today_mutator_id()
	var mut: Dictionary = ContentDB.mutator(mut_id)
	var armed = Game.armed_mutator != ""
	# Daily rule: optional, more ash if taken. A framed card, not a loose line.
	var today_card = PanelContainer.new()
	today_card.add_theme_stylebox_override("panel", _box("selected" if armed else "card", Color.WHITE, 30, 20))
	var today_row = HBoxContainer.new()
	today_row.add_theme_constant_override("separation", 12)
	today_card.add_child(today_row)
	var words = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	today_row.add_child(words)
	var today = _label("TODAY  %s" % str(mut.get("name", "Quiet")).to_upper(), 24, Palette.EMBER if armed else Palette.GOLD, true)
	words.add_child(today)
	var rule = _label(str(mut.get("desc", "")), 22, Palette.ASH_DIM, false)
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(rule)
	var take = _button("ARMED" if armed else "TAKE", func():
		Game.arm_today()
		_defer_refresh(), true)
	take.custom_minimum_size = Vector2(170, 84)
	take.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if armed:
		_style_button(take, "selected")
	today_row.add_child(take)
	var skip = _button("SKIP", func():
		Game.skip_mutator()
		_defer_refresh(), true)
	skip.custom_minimum_size = Vector2(150, 84)
	skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	today_row.add_child(skip)
	box.add_child(today_card)
	var ver = _label(Game.VERSION, 24, Palette.ASH_DIM, true)
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 0.0
	ver.anchor_bottom = 0.0
	ver.offset_right = -maxf(24.0, safe.z + 8.0)
	ver.offset_left = ver.offset_right - 176.0
	ver.offset_top = max(18.0, safe.y)
	ver.offset_bottom = ver.offset_top + 36
	ver.custom_minimum_size = Vector2(160, 30)
	ver.clip_text = true
	root.add_child(ver)

func _weapons() -> void:
	if weapon_pick == "" or not ContentDB.weapons.has(weapon_pick):
		weapon_pick = Game.selected_weapon()
	var dim = _dim()
	root.add_child(dim)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("WEAPON", 60, Palette.ASH, true))
	var open_n = 0
	for id in ContentDB.weapon_order:
		if SaveManager.data.unlocked_weapons.has(id):
			open_n += 1
	box.add_child(_label("%d of %d open. Unlocked by the run, never by a timer or a price." % [open_n, ContentDB.weapon_order.size()], 26, Palette.ASH_DIM, false))
	# Sixteen weapons sit in a two-column grid that scrolls.
	var scroll = ScrollContainer.new()
	scroll.name = "WeaponScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid = GridContainer.new()
	grid.name = "WeaponGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var picked_btn: Control = null
	for id in ContentDB.weapon_order:
		var w: Dictionary = ContentDB.weapon(id)
		var unlocked = SaveManager.data.unlocked_weapons.has(id)
		var mark = "EQUIPPED" if SaveManager.data.selected_weapon == id else ("" if unlocked else "LOCKED")
		var label = str(w.get("name", id))
		if mark != "":
			label += "\n" + mark
		elif SaveManager.data.get("evolutions", []).has(id):
			label += "\nEVOLVED"
		else:
			label += "\nMastery " + ["—", "I", "II", "III"][Game.mastery_rank(id)]
		var b = _button(label, func(i=id):
			weapon_pick = i
			_defer_refresh()
		)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 104)
		b.add_theme_font_size_override("font_size", 26)
		b.clip_text = true
		if weapon_pick == id:
			_style_button(b, "selected")
			picked_btn = b
		if not unlocked:
			b.add_theme_color_override("font_color", Palette.ASH_DIM)
		grid.add_child(b)
	if picked_btn != null:
		_scroll_to(scroll, picked_btn)
	var wsel: Dictionary = ContentDB.weapon(weapon_pick)
	var body = _label(str(wsel.get("summary", "")), 28, Palette.ASH, false)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)
	var rank = Game.mastery_rank(weapon_pick)
	var ranks: Array = wsel.get("ranks", [])
	var rank_line = "Mastery %s" % ["—", "I", "II", "III"][rank]
	if rank > 0 and rank - 1 < ranks.size():
		rank_line += "  ·  " + str(ranks[rank - 1])
	elif rank == 0:
		rank_line += "  ·  Play to learn the first step."
	var rl = _label(rank_line, 26, Palette.GOLD, false)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rl)
	var evo: Dictionary = wsel.get("evolve", {})
	if not evo.is_empty():
		var cat = str(ContentDB.upgrade(str(evo.get("with", ""))).get("name", evo.get("with", "")))
		var el = _label("EVOLVES  Max its upgrades + %s  ->  %s" % [cat, str(evo.get("name", ""))], 26, Color("fee761"), false)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(el)
	if SaveManager.data.unlocked_weapons.has(weapon_pick):
		box.add_child(_button("EQUIP", func():
			Game.equip_weapon(weapon_pick)
			_defer_refresh()
		))
	else:
		box.add_child(_label(str(wsel.get("unlock", "Locked")), 28, Palette.EMBER, false))
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _tree() -> void:
	if node_pick == "" and ContentDB.node_order.size() > 0:
		node_pick = str(ContentDB.node_order[0])
	var dim = _dim()
	root.add_child(dim)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 32, 36)
	root.add_child(box)
	box.add_child(_label("ASH TREE", 60, Palette.ASH, true))
	box.add_child(_label("ASH  %d     One currency. Nothing here doubles your damage." % int(SaveManager.data.ash), 28, Palette.GOLD, false))
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 720)
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for id in ContentDB.node_order:
		var n: Dictionary = ContentDB.node(id)
		var owned = SaveManager.data.nodes.has(id)
		var ready = _node_ready(id)
		var state = "LEARNED" if owned else ("LEARN" if ready else "LOCKED")
		var b = _button("%s    %d    %s" % [n.get("name", id), int(n.get("cost", 0)), state], func(i=id):
			node_pick = i
			_defer_refresh()
		)
		if node_pick == id:
			_style_button(b, "selected")
		if owned:
			b.add_theme_color_override("font_color", Palette.GOOD)
		elif not ready:
			b.add_theme_color_override("font_color", Palette.ASH_DIM)
		list.add_child(b)
	var sf_lv = Game.soul_forging_level()
	var sf_cost = Game.soul_forging_cost()
	var sf_btn = _button("SOUL FORGING  LV %d    %d ASH    +%d%% ASH & COINS" % [sf_lv, sf_cost, sf_lv], func():
		if Game.try_soul_forge():
			_defer_refresh()
	)
	sf_btn.name = "SoulForgeButton"
	sf_btn.disabled = int(SaveManager.data.ash) < sf_cost
	if not sf_btn.disabled:
		_style_button(sf_btn, "selected")
	list.add_child(sf_btn)
	var nsel: Dictionary = ContentDB.node(node_pick)
	var detail = _label(str(nsel.get("desc", "")), 30, Palette.ASH, false)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(detail)
	var reqs: Array = nsel.get("requires", [])
	if reqs.size() > 0:
		var names: Array = []
		for r in reqs:
			names.append(str(ContentDB.node(str(r)).get("name", r)))
		box.add_child(_label("Needs  " + ", ".join(names), 26, Palette.ASH_DIM, false))
	if SaveManager.data.nodes.has(node_pick):
		box.add_child(_label("Already learned.", 28, Palette.GOOD, false))
	elif _node_ready(node_pick) and int(SaveManager.data.ash) >= int(nsel.get("cost", 999)):
		box.add_child(_button("LEARN", func():
			if Game.try_buy(node_pick):
				AudioDirector.play("draft", 0.0, 1.2)
			_defer_refresh()
		))
	else:
		box.add_child(_label("Not available yet.", 28, Palette.ASH_DIM, false))
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _node_ready(id: String) -> bool:
	var n: Dictionary = ContentDB.node(id)
	for r in n.get("requires", []):
		if not SaveManager.data.nodes.has(r):
			return false
	return true

func _settings() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_fill_margins(box, 40, 48)
	root.add_child(box)
	box.add_child(_label("SETTINGS", 64, Palette.ASH, true))
	var scroll = ScrollContainer.new()
	scroll.name = "SettingsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "SettingsList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)
	var acct_btn = _button("ACCOUNT & CLOUD SAVE", func(): Game.open_account())
	acct_btn.name = "AccountButton"
	_primary(acct_btn)
	list.add_child(acct_btn)
	if AuthService != null:
		var st_lbl = _label(AuthService.status_summary(), 24, Palette.GOLD, false)
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(st_lbl)
	list.add_child(_slider_row("MUSIC", "music"))
	list.add_child(_slider_row("SFX", "sfx"))
	list.add_child(_toggle("VIBRATION", "vibration"))
	list.add_child(_toggle("SCREEN SHAKE", "shake"))
	list.add_child(_toggle("DAMAGE NUMBERS", "damage_numbers"))
	if OS.has_feature("web"):
		var quiet = _label("iPhone Safari stays quiet until the first tap. That tap starts music and effects.", 26, Palette.GOLD, false)
		quiet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(quiet)
	var note = _label("Saves are kept on this device and backed up through iOS iCloud / Device Backup or your optional Account & Cloud Save. No analytics. This build does not load ads. When ads are turned on, one optional rewarded ad can be offered after a run, and Google AdMob collects what their SDK collects. Purchases are handled by the Apple App Store (StoreKit) and only change colors, or add one draft reroll on the Supporter pack. Combat stats are not for sale.", 26, Palette.ASH_DIM, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	var credits = _label("Art and fonts by Kenney (www.kenney.nl), CC0 1.0. Thank you, Kenney.", 26, Palette.ASH_DIM, false)
	credits.name = "Credits"
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(credits)
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _slider_row(title: String, key: String) -> VBoxContainer:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(_label(title, 28, Palette.ASH, true))
	var s = HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(SaveManager.setting(key, 0.5))
	s.focus_mode = Control.FOCUS_NONE
	_style_slider(s)
	s.value_changed.connect(func(v):
		SaveManager.data.settings[key] = v
		AudioDirector.apply_volumes()
	)
	s.drag_ended.connect(func(_c): SaveManager.save_now())
	s.value_changed.connect(func(_v): pass)
	# Clicking the track also commits.
	s.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and not ev.pressed:
			SaveManager.save_now()
	)
	box.add_child(s)
	return box

func _toggle(title: String, key: String) -> Button:
	var on = bool(SaveManager.setting(key, true))
	return _button("%s    %s" % [title, "ON" if on else "OFF"], func():
		SaveManager.data.settings[key] = not bool(SaveManager.setting(key, true))
		SaveManager.save_now()
		if key == "shake" and not bool(SaveManager.setting("shake", true)):
			Game.trauma = 0.0
		_defer_refresh()
	)

var draft_margin: MarginContainer
var draft_slide := 0.0
var draft_age := 0.0
var draft_cards: Array = []
var flash_rect: ColorRect
const DRAFT_TAP_GUARD := 0.3

func _draft() -> void:
	root.add_child(_dim(0.72))
	draft_slide = 0.0
	draft_age = 0.0
	draft_cards = []
	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 200)
	margin.add_theme_constant_override("margin_bottom", 120)
	root.add_child(margin)
	draft_margin = margin
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(box)
	var head = _label("CHOOSE ONE", 56, Color("fee761"), true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var sub_text = "%d of %d arts" % [Game.slots.size(), Game.SLOT_CAP]
	if not Game.active_sets.is_empty():
		sub_text += "  ·  " + ", ".join(PackedStringArray(Game.active_sets))
	var sub = _label(sub_text, 26, Palette.ASH_DIM, false)
	sub.clip_text = true
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	for i in Game.choices.size():
		var id = str(Game.choices[i])
		var up: Dictionary = ContentDB.upgrade(id)
		var line = str(up.get("desc", ""))
		var rank = int(Game.ranks.get(id, 0))
		var tag = "NEW"
		if rank > 0:
			tag = "RANK %s" % ["I", "II", "III", "IV"][mini(rank, 3)]
		if id.begins_with("arm_"):
			tag = "WEAPON"
		var el = str(up.get("element", ""))
		if el != "":
			tag = "%s  %s" % [tag, str(ContentDB.element_set(el).get("label", el.to_upper()))]
		var foot = Game.synergy_if_added(id)
		var card = _card(str(up.get("name", id)), line, foot, func(ii=i):
			Game.choose(ii)
		, true, ArtBank.upgrade_icon(id), true, tag)
		card.modulate.a = 0.0
		box.add_child(card)
		draft_cards.append(card)
	if Game.rerolls_left() > 0:
		box.add_child(_button("REROLL  %d" % Game.rerolls_left(), func():
			Game.try_reroll_draft()
		))

## Card entrance: each card pops in 70 ms after the last, overshoots, settles.
static func card_pop(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	var c1 = 1.70158
	var c3 = c1 + 1.0
	var u = t - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u

func _animate_draft(dt: float) -> void:
	draft_age += dt
	for i in draft_cards.size():
		var card = draft_cards[i]
		if card == null or not is_instance_valid(card):
			continue
		var t = clampf((draft_age - 0.05 - 0.07 * float(i)) / 0.24, 0.0, 1.0)
		var k = card_pop(t)
		card.pivot_offset = card.size * 0.5
		card.scale = Vector2.ONE * lerpf(0.7, 1.0, k)
		card.modulate.a = clampf(t * 2.0, 0.0, 1.0)

func _replace() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 32, 28)
	root.add_child(box)
	box.add_child(_label("SIX ARTS", 54, Palette.ASH, true))
	box.add_child(_label("Choose one to overwrite, or keep what you have.", 28, Palette.ASH_DIM, false))
	var up: Dictionary = ContentDB.upgrade(Game.pending)
	box.add_child(_card(str(up.get("name", Game.pending)), str(up.get("desc", "")), "New art", func(): pass, false))
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for i in Game.slots.size():
		var sid = str(Game.slots[i])
		var su: Dictionary = ContentDB.upgrade(sid)
		list.add_child(_button("REPLACE  %s" % Game.slot_label(sid), func(ii=i):
			Game.confirm_replace(ii)
		))
		var d = _label(str(su.get("desc", "")), 24, Palette.ASH_DIM, false)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(d)
	box.add_child(_button("KEEP THE SIX", func(): Game.discard_pending()))

func _end() -> void:
	if Game.pending_drop != "":
		_drop_card(Game.pending_drop, Game.pending_drop_text, true)
		return
	if Game.pending_relic != "":
		_drop_card(Game.pending_relic, Game.pending_relic_text, true, "BOSS RELIC")
		return
	root.add_child(_dim(0.78))
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill_margins(box, 48, 100)
	root.add_child(box)
	var victory = Game.phase == Game.Phase.VICTORY
	var pic = TextureRect.new()
	pic.texture = ArtBank.tile(89) if victory else ArtBank.tile(65)
	pic.custom_minimum_size = Vector2(192, 192)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	var head = _label("VICTORY" if victory else "DEFEATED", 88, Color("fee761") if victory else Palette.ASH, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_constant_override("shadow_offset_y", 9)
	head.add_theme_color_override("font_shadow_color", Color("a32e2b") if victory else Color("3f2631"))
	box.add_child(head)
	var why = _label(Game.cause, 28, Palette.ASH_DIM, false)
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(why)
	if not victory and Game.stage_id > 0 and Game.mode == "campaign":
		var falls = Game.stage_falls(Game.stage_id)
		var now_r = Game.resolve_for(falls)
		var next_r = Game.resolve_for(falls + 1)
		var line = ""
		if now_r > 0:
			line = "RESOLVE: next try starts with +%d heart%s." % [now_r, "" if now_r == 1 else "s"]
		elif next_r > now_r:
			line = "One more fall here and you start with +1 heart."
		if line != "":
			var rl = _label(line, 26, Palette.GOLD, false)
			rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(rl)
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box("card", Color.WHITE, 36, 24))
	box.add_child(panel)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	panel.add_child(grid)
	var rows = [
		["STAGE", "%02d" % Game.stage_id],
		["TIME", _clock(Game.time_alive)],
		["FOES", str(Game.kills)],
		["SCORE", str(Game.score) + ("  NEW BEST" if Game.was_best else "")],
		["ASH", "+%d" % int(Game.ash_gained)],
	]
	if Game.mode != "campaign":
		rows[0] = ["MODE", str(Modes.info(Game.mode).get("name", "Mode")).to_upper()]
		if Game.mode == "endless" or Game.mode == "bossrush":
			rows.insert(3, ["BOSSES", str(Game.bosses_felled)])
	for r in rows:
		var k = _label(r[0], 32, Palette.ASH_DIM, true)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(k)
		var v = _label(r[1], 32, Color("fee761") if r[0] == "ASH" else Palette.ASH, true)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
	# Name what this run unlocked (weapons and heroes).
	var fresh = PackedStringArray()
	for wid in Game.newly_unlocked:
		fresh.append("%s (weapon)" % str(ContentDB.weapon(str(wid)).get("name", wid)))
	for hid in Game.newly_heroes:
		fresh.append("%s (hero)" % str(ContentDB.hero(str(hid)).get("name", hid)))
	if not fresh.is_empty():
		var nl = _label("NEW  " + ", ".join(fresh), 28, Color("fee761"), false)
		nl.name = "NewUnlocks"
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(nl)
	var meta_lines = _meta_lines()
	if meta_lines != "":
		var mlab = _label(meta_lines, 26, Palette.GOLD, false)
		mlab.name = "MetaLines"
		mlab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mlab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(mlab)
	if Game.mode_best_note != "" or Game.mode_prize > 0:
		var note = Game.mode_best_note
		if Game.mode_prize > 0:
			note = (note + "   " if note != "" else "") + "PRIZE +%d ASH" % Game.mode_prize
		var ml = _label(note, 30, Color("fee761"), true)
		ml.name = "ModeBest"
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(ml)
	box.add_child(_spacer(12))
	var in_mode = Game.mode != "campaign"
	var again = _button("PLAY AGAIN" if (not victory or in_mode) else "NEXT STAGE", func():
		if in_mode:
			if not Game.restart_mode():
				Game.to_title()
				Game.open_modes()
		elif victory and Game.stage_unlocked(Game.stage_id + 1) and Game.stage_id < ContentDB.stage_count():
			Game.begin_stage(Game.stage_id + 1)
		else:
			Game.start_run()
	)
	again.add_theme_font_size_override("font_size", 48)
	again.custom_minimum_size = Vector2(720, 140)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_primary(again)
	box.add_child(again)
	if in_mode:
		var both = _pair("MODES", func():
			Game.to_title()
			Game.open_modes()
		, "TITLE", func(): Game.to_title())
		both.custom_minimum_size = Vector2(720, 96)
		both.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(both)
	else:
		var home = _button("TITLE", func(): Game.to_title())
		home.custom_minimum_size = Vector2(480, 96)
		home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(home)

func _clock(t: float) -> String:
	var s = int(maxf(0.0, t))
	return "%d:%02d" % [int(s / 60), s % 60]

func _shop() -> void:
	# A grid of item cards: preview, name, the price string Play returns, owned/equipped.
	const MonetizationConfig = preload("res://scripts/monetization_config.gd")
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_fill_margins(box, 32, 36)
	root.add_child(box)
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 24)
	var titles = VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	titles.add_child(_label("SHOP", 60, Palette.ASH, true))
	var intro = _label("Colours only. Nothing here changes damage, odds, reach or i-frames.", 24, Palette.ASH_DIM, false)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(intro)
	head.add_child(titles)
	# The equipped look, drawn with the same armor shader as the fight.
	head.add_child(_knight_view("idle", 1))
	box.add_child(head)
	if IAPService.status_text != "":
		var st = _label(IAPService.status_text, 24, Palette.GOLD, false)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(st)
	var scroll = ScrollContainer.new()
	scroll.name = "ShopScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)
	var grid = GridContainer.new()
	grid.name = "ShopGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for pid in MonetizationConfig.SHOP_ORDER:
		grid.add_child(_shop_card(pid, MonetizationConfig.product(pid), MonetizationConfig.PREVIEW_LOOK.get(pid, ["steel", "ash", ""])))
	list.add_child(_label("YOUR LOOKS", 32, Palette.ASH, true))
	var looks = GridContainer.new()
	looks.name = "LooksGrid"
	looks.columns = 4
	looks.add_theme_constant_override("h_separation", 12)
	looks.add_theme_constant_override("v_separation", 12)
	looks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(looks)
	for knight in SaveManager.data.cosmetics.owned_knights:
		looks.add_child(_look_tile("ARMOR", str(knight), str(knight) == SaveManager.knight_id(), [str(knight), SaveManager.cape_id(), ""], func(i=str(knight)):
			SaveManager.try_equip_knight(i)
			_defer_refresh()
		))
	for cape in SaveManager.data.cosmetics.owned_capes:
		looks.add_child(_look_tile("CAPE", str(cape), str(cape) == SaveManager.cape_id(), [SaveManager.knight_id(), str(cape), ""], func(i=str(cape)):
			SaveManager.try_equip_cape(i)
			_defer_refresh()
		))
	for trail in SaveManager.data.cosmetics.owned_trails:
		looks.add_child(_look_tile("TRAIL", str(trail), str(trail) == SaveManager.trail_id(), ["", "", str(trail)], func(i=str(trail)):
			SaveManager.try_equip_trail(i)
			_defer_refresh()
		))
	var foot = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	var restore = _button("RESTORE", func():
		IAPService.restore_purchases()
	)
	restore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(restore)
	var back = _button("BACK", func(): Game.back_to_title())
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(back)
	box.add_child(foot)

## True when the look a product previews is the one being worn right now.
func _look_worn(look: Array) -> bool:
	var k = str(look[0]) == "" or str(look[0]) == SaveManager.knight_id()
	var c = str(look[1]) == "" or str(look[1]) == SaveManager.cape_id()
	var t = str(look[2]) == "" or str(look[2]) == SaveManager.trail_id()
	return k and c and t

func _shop_card(pid: String, spec: Dictionary, look: Array) -> Control:
	var owned = SaveManager.owns_product(pid)
	var worn = owned and _look_worn(look)
	var wrap = PanelContainer.new()
	wrap.name = "Card_" + pid
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_stylebox_override("panel", _box("card_gold" if worn else "card", Color.WHITE, 18, 18))
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	wrap.add_child(v)
	v.add_child(_look_preview(look, 1, 200))
	var nm = _label(str(spec.get("title", pid)).to_upper(), 30, Color("fee761") if pid == "supporter_pack" else Palette.EMBER, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var blurb = _label(str(spec.get("blurb", "")), 22, Palette.ASH, false)
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(0, 54)
	v.add_child(blurb)
	if worn:
		v.add_child(_badge("EQUIPPED", Color("fee761")))
	elif owned:
		var eq = _button("OWNED  -  EQUIP", func(l=look):
			_wear(l)
		, true)
		eq.add_theme_color_override("font_color", Palette.GOOD)
		v.add_child(eq)
	else:
		var label = IAPService.price_label(pid)
		var buy = _button(label, func(i=pid):
			IAPService.purchase(i)
		, true)
		buy.name = "Price"
		if label == "Unavailable" or label == "Pending":
			buy.disabled = true
		else:
			_primary(buy)
		v.add_child(buy)
	return wrap

func _wear(look: Array) -> void:
	if str(look[0]) != "":
		SaveManager.try_equip_knight(str(look[0]))
	if str(look[1]) != "":
		SaveManager.try_equip_cape(str(look[1]))
	if str(look[2]) != "":
		SaveManager.try_equip_trail(str(look[2]))
	_defer_refresh()

func _badge(text: String, col: Color) -> Control:
	var p = PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 72)
	p.add_theme_stylebox_override("panel", _box("plaque", Color.WHITE, 12, 8))
	var l = _label(text, 26, col, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

func _look_tile(kind: String, id: String, worn: bool, look: Array, cb: Callable) -> Control:
	var b = Button.new()
	b.name = "Look_%s_%s" % [kind, id]
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 236)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(b, "selected" if worn else "quiet")
	b.pressed.connect(func():
		AudioDirector.play("ui", 0.02, 1.05)
		cb.call()
	)
	var v = VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 10
	v.offset_bottom = -10
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	v.add_child(_look_preview(look, 1, 110, true))
	var l = _label("%s\n%s" % [kind, id.to_upper()], 18, Color("fee761") if worn else Palette.ASH, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	# Every tile has three lines so worn and unworn tiles line up in the grid.
	var w = _label("WORN" if worn else "TAP TO WEAR", 16, Palette.GOOD if worn else Palette.ASH_DIM, true)
	w.name = "LookState"
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(w)
	return b

## A knight (in the given armor and cape) and/or a dash-trail strip, drawn with the fight shader.
func _look_preview(look: Array, times: int, h: int, small: bool = false) -> Control:
	var frame = PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2(0, h)
	frame.add_theme_stylebox_override("panel", _box("bar_frame", Color.WHITE, 6, 6))
	var v = VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	frame.add_child(v)
	var armor = str(look[0])
	var cape = str(look[1])
	var trail = str(look[2])
	if armor != "" or cape != "":
		var tex: Texture2D = ArtBank.knight_frame("idle", 0.0) if small else ArtBank.knight_pair
		var r = TextureRect.new()
		r.texture = tex
		r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if tex != null:
			var sc = 0.75 if small else float(times)
			r.custom_minimum_size = Vector2(tex.get_width(), tex.get_height()) * sc
			var m = Game.paint_armor(null)
			var ramp: Array = Palette.KNIGHT_RAMPS.get(armor if armor != "" else SaveManager.knight_id(), Palette.KNIGHT_RAMPS.steel)
			m.set_shader_parameter("ramp_d", ramp[0])
			m.set_shader_parameter("ramp_m", ramp[1])
			m.set_shader_parameter("ramp_l", ramp[2])
			m.set_shader_parameter("accent", Palette.cape_accent(Palette.CAPES.get(cape if cape != "" else SaveManager.cape_id(), Palette.CAPES.ash)))
			m.set_shader_parameter("edge", 16.0 if tex == ArtBank.knight_pair else 1000.0)
			r.material = m
		v.add_child(r)
	if trail != "":
		v.add_child(_trail_strip(Palette.TRAILS.get(trail, Palette.EMBER), small))
	return frame

## Dash trail swatch: a row of art-pixel dashes that fade toward the tail, like the in-run trail.
func _trail_strip(col: Color, small: bool) -> Control:
	var strip = HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 6)
	var n = 6 if small else 9
	for i in n:
		var d = ColorRect.new()
		var big = i % 3 != 0
		d.custom_minimum_size = Vector2(12, 12) if big else Vector2(6, 6)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var c = col
		c.a = 0.35 + 0.65 * float(i + 1) / float(n)
		d.color = c
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(d)
	return strip

func _card(title: String, body: String, foot: String, cb: Callable, enabled: bool = true, icon: Texture2D = null, tall: bool = false, tag: String = "") -> Control:
	var wrap = Control.new()
	wrap.custom_minimum_size = Vector2(0, 252 if tall else 132)
	wrap.clip_contents = false
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel = Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _box("card_gold" if tall else "card"))
	wrap.add_child(panel)
	var row = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 30
	row.offset_top = 24
	row.offset_right = -30
	row.offset_bottom = -24
	row.add_theme_constant_override("separation", 24)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)
	if icon != null:
		var slot = Panel.new()
		var side = 144 if tall else 84
		slot.custom_minimum_size = Vector2(side, side)
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_theme_stylebox_override("panel", _box("bar_frame", Color.WHITE, 0, 0))
		row.add_child(slot)
		var ir = TextureRect.new()
		ir.texture = icon
		ir.set_anchors_preset(Control.PRESET_CENTER)
		var art = 112 if tall else 64
		ir.offset_left = -art / 2
		ir.offset_top = -art / 2
		ir.offset_right = art / 2
		ir.offset_bottom = art / 2
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ir.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(ir)
	var v = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	var head = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var tl = _label(title.to_upper(), 40 if tall else 32, Color("fee761") if tall else Palette.EMBER, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if tag != "":
		head.add_child(_label(tag, 24, Palette.ASH_DIM, true))
	var bl = _label(body, 30 if tall else 24, Palette.ASH, false)
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(bl)
	if foot != "":
		v.add_child(_label(foot, 24, Palette.GOLD, true))
	if enabled:
		var hit = Button.new()
		hit.set_anchors_preset(Control.PRESET_FULL_RECT)
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		var empty = StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			hit.add_theme_stylebox_override(state, empty)
		hit.button_down.connect(func():
			wrap.modulate = Color(1.2, 1.15, 1.0)
		)
		hit.button_up.connect(func():
			wrap.modulate = Color.WHITE
		)
		hit.pressed.connect(func():
			# Ignore taps that land before the cards have settled: a dash tap must not pick a card.
			if Game.phase == Game.Phase.DRAFT and draft_age < DRAFT_TAP_GUARD:
				return
			AudioDirector.play("ui", 0.02, 1.0)
			cb.call()
		)
		wrap.add_child(hit)
	return wrap

func _link_row(names: Array, calls: Array) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	for i in names.size():
		var cb: Callable = calls[i]
		var b = _button(str(names[i]), cb, true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 90)
		b.add_theme_font_size_override("font_size", 32)
		row.add_child(b)
	return row

func _spacer(h: float) -> Control:
	var c = Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _pair(a: String, ca: Callable, b: String, cb: Callable, quiet: bool = false) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var ba = _button(a, ca, quiet)
	var bb = _button(b, cb, quiet)
	for btn in [ba, bb]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not quiet:
			btn.custom_minimum_size = Vector2(0, 90)
		row.add_child(btn)
	return row

func _next_stage() -> int:
	var count = ContentDB.stage_count()
	for i in range(1, count + 1):
		if not Game.stage_unlocked(i):
			return max(1, i - 1)
		var cleared = false
		for s in SaveManager.data.get("cleared_stages", []):
			if int(s) == i:
				cleared = true
				break
		if not cleared:
			return i
	return max(1, count)

## Scroll a list so `target` sits near the top, once the container has laid out.
func _scroll_to(scroll: ScrollContainer, target: Control) -> void:
	for _i in 3:
		await get_tree().process_frame
		if not is_instance_valid(scroll) or not is_instance_valid(target):
			return
	scroll.scroll_vertical = maxi(0, int(target.position.y) - 160)

func _stages() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 28, 36)
	root.add_child(box)
	box.add_child(_label("STAGES", 60, Palette.ASH, true))
	box.add_child(_label("Clear one to open the next. First clear drops gear.", 28, Palette.ASH_DIM, false))
	var max_asc = Game.max_ascension_unlocked()
	if max_asc > 0:
		var asc_cur = Game.ascension_tier()
		var asc_btn = _button("%s   (+%d%% ASH)" % [Game.ascension_label(asc_cur).to_upper(), asc_cur * 20], func():
			Game.set_ascension_tier((asc_cur + 1) % (max_asc + 1))
			_defer_refresh(), true)
		asc_btn.name = "AscensionPicker"
		asc_btn.custom_minimum_size = Vector2(0, 78)
		asc_btn.add_theme_font_size_override("font_size", 24)
		if asc_cur > 0:
			_style_button(asc_btn, "selected")
		box.add_child(asc_btn)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)
	var target: Control = null
	for i in range(1, ContentDB.stage_count() + 1):
		var st: Dictionary = ContentDB.stage(i)
		var open = Game.stage_unlocked(i)
		# A header for each biome with its hazard
		var bio: Dictionary = ContentDB.biome_for_stage(i)
		if not bio.is_empty() and int(bio.get("first", 0)) == i:
			var head = _label("%s   %d-%d" % [str(bio.get("name", "")).to_upper(), int(bio.first), int(bio.get("last", i))], 34, Palette.EMBER, true)
			list.add_child(head)
			var hb = _label("%s: %s" % [str(bio.get("hazard_name", "")), str(bio.get("hazard_blurb", ""))], 22, Palette.ASH_DIM, false)
			hb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(hb)
		var cleared = false
		for s in SaveManager.data.get("cleared_stages", []):
			if int(s) == i:
				cleared = true
		var goal = "Defeat %s" % str(ContentDB.kind(str(st.get("boss", ""))).get("name", "boss")) if str(st.get("boss", "")) != "" else "Hold %d:%02d" % [int(int(st.get("clear", 0)) / 60), int(st.get("clear", 0)) % 60]
		var mix = ""
		var Rules = load("res://scripts/gear_logic.gd")
		mix = Rules.mix_names(st)
		var mark = "CLEAR" if cleared else ("OPEN" if open else "LOCKED")
		var res = Game.resolve_for(Game.stage_falls(i)) if (open and not cleared) else 0
		if res > 0:
			mark += "   RESOLVE +%d HEART%s" % [res, "" if res == 1 else "S"]
		var text = "%02d  %s\n%s\n%s  ·  %d ash" % [i, str(st.get("name", "")).to_upper(), mix, goal, int(st.get("reward", 0))]
		var b = _button(text if open else "%02d  LOCKED" % i, func(n=i):
			if Game.stage_unlocked(n):
				Game.begin_stage(n)
		)
		b.custom_minimum_size = Vector2(0, 132)
		b.add_theme_font_size_override("font_size", 28)
		if not open:
			b.add_theme_color_override("font_color", Palette.ASH_DIM)
			b.disabled = true
		elif cleared:
			b.add_theme_color_override("font_color", Palette.GOOD)
		# The CLEAR / OPEN mark sits in one cell with its own card.
		var cell = VBoxContainer.new()
		cell.name = "StageCell%d" % i
		cell.add_theme_constant_override("separation", 2)
		cell.add_child(b)
		var foot = _label(mark, 22, Palette.GOLD if open else Palette.ASH_DIM, false)
		foot.name = "StageMark"
		cell.add_child(foot)
		list.add_child(cell)
		if open and not cleared and target == null:
			target = cell
	if target != null:
		_scroll_to(scroll, target)
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _gear() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_fill_margins(box, 24, 28)
	root.add_child(box)
	box.add_child(_label("GEAR", 56, Palette.ASH, true))
	box.add_child(_label("ASH  %d    Gear never adds damage." % int(SaveManager.data.ash), 28, Palette.GOLD, false))
	if not Game.last_forge.is_empty():
		box.add_child(_forge_card())
	else:
		box.add_child(_equipped_row())
		var Rg = load("res://scripts/gear_logic.gd")
		var on = PackedStringArray()
		var counts: Dictionary = Rg.set_counts()
		for sid in counts:
			if int(counts[sid]) >= 2:
				on.append("%s %d/3" % [str(ContentDB.gear_set(str(sid)).get("name", sid)), int(counts[sid])])
		if not on.is_empty():
			var sl = _label("SETS  " + ", ".join(on), 24, Color("fee761"), false)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(sl)
		var rt = _label("RETEMPER  reroll a piece's bonus stats, keep the better roll", 22, Palette.ASH_DIM, false)
		rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(rt)
		box.add_child(_retemper_row())
		box.add_child(_label("FORGE", 32, Palette.EMBER, true))
		for band in [1, 2, 3]:
			var Rules = load("res://scripts/gear_logic.gd")
			var cost = Rules.forge_cost(band)
			var open = Rules.band_unlocked(band)
			var slot_row = HBoxContainer.new()
			slot_row.add_theme_constant_override("separation", 8)
			for slot in ContentDB.FORGE_SLOTS:
				var text = "%s\n%d ASH" % [slot.to_upper(), cost] if open else "%s\nSTAGE %d" % [slot.to_upper(), Rules.band_need(band)]
				var b = _button(text, func(sl=slot, bd=band):
					Game.try_forge(sl, bd)
					_defer_refresh()
				)
				b.disabled = not open
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.custom_minimum_size = Vector2(0, 84)
				b.add_theme_font_size_override("font_size", 20)
				b.clip_text = true
				slot_row.add_child(b)
			box.add_child(slot_row)
			var blurb = _label(Rules.forge_blurb(band), 24, Palette.ASH_DIM, false)
			blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(blurb)
		if Game.forge_note != "":
			box.add_child(_label(Game.forge_note, 26, Palette.DANGER, false))
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var grid = VBoxContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 8)
	scroll.add_child(grid)
	var ids: Array = ContentDB.gear_order.duplicate()
	# Pieces you own come first (best tier on top), locked ones after.
	var owned_now = SaveManager.data.get("owned_gear", {})
	ids.sort_custom(func(a, b):
		var oa = typeof(owned_now) == TYPE_DICTIONARY and owned_now.has(a)
		var ob = typeof(owned_now) == TYPE_DICTIONARY and owned_now.has(b)
		if oa != ob:
			return oa
		var ta = int(ContentDB.gear_item(a).get("tier", 0))
		var tb = int(ContentDB.gear_item(b).get("tier", 0))
		if ta == tb:
			return str(ContentDB.gear_item(a).get("name", "")) < str(ContentDB.gear_item(b).get("name", ""))
		return ta > tb
	)
	for id in ids:
		grid.add_child(_gear_row(str(id)))
	box.add_child(_button("BACK", func():
		Game.last_forge = {}
		Game.forge_note = ""
		Game.back_to_title()
	))

## Retemper (reroll sub-stats, keep the better roll) for each equipped piece.
func _retemper_row() -> HBoxContainer:
	var Rules = load("res://scripts/gear_logic.gd")
	var row = HBoxContainer.new()
	row.name = "RetemperRow"
	row.add_theme_constant_override("separation", 10)
	for slot in ContentDB.GEAR_SLOTS:
		var id = str(SaveManager.data.get("equipped_gear", {}).get(slot, ""))
		if bool(ContentDB.gear_item(id).get("unique", false)) or slot == "relic":
			# Relics have fixed stats; nothing to retemper.
			continue
		var cost = Rules.reroll_cost(int(ContentDB.gear_item(id).get("tier", 1))) if id != "" else 0
		var b = _button("%s\n%d ASH" % [slot.to_upper(), cost] if id != "" else "%s\n-" % slot.to_upper(), func(i=id):
			Game.try_retemper(i)
			_defer_refresh()
		, true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 72)
		b.add_theme_font_size_override("font_size", 18)
		b.clip_text = true
		b.disabled = id == "" or int(SaveManager.data.ash) < cost
		row.add_child(b)
	return row

func _equipped_row() -> GridContainer:
	# Six slots in two rows of three.
	var row = GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	for slot in ContentDB.GEAR_SLOTS:
		var id = str(SaveManager.data.get("equipped_gear", {}).get(slot, ""))
		var frame = EmptySlot.new()
		frame.custom_minimum_size = Vector2(0, 124)
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frame.empty = id == ""
		if id != "":
			frame.tier_color = ContentDB.tier_color(int(ContentDB.gear_item(id).get("tier", 1)))
		var v = VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 10
		v.offset_right = -10
		v.offset_top = 12
		v.offset_bottom = -12
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(v)
		if id == "":
			var lab = _label(slot.to_upper(), 26, Palette.ASH_DIM, true)
			lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(lab)
			var sub = _label("EMPTY" if slot != "relic" else "BOSS DROP", 22, Palette.ASH_DIM, false)
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(sub)
		else:
			var piece: Dictionary = ContentDB.gear_item(id)
			var col = ContentDB.tier_color(int(piece.get("tier", 1)))
			var lab2 = _label(str(piece.get("name", id)), 22, Palette.ASH, true)
			lab2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lab2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(lab2)
			var tl = _label(ContentDB.tier_name(int(piece.get("tier", 1))).to_upper(), 22, col, true)
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(tl)
			var eq = _label(slot.to_upper(), 20, Palette.GOLD, true)
			eq.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(eq)
		row.add_child(frame)
	return row

func _gear_row(id: String) -> Control:
	var piece: Dictionary = ContentDB.gear_item(id)
	var owned: Dictionary = SaveManager.data.get("owned_gear", {})
	var has = typeof(owned) == TYPE_DICTIONARY and owned.has(id)
	var tier = int(piece.get("tier", 1))
	var col = ContentDB.tier_color(tier)
	var slot = str(piece.get("slot", ""))
	var equipped = str(SaveManager.data.get("equipped_gear", {}).get(slot, "")) == id
	var wrap = Panel.new()
	var sub_n = 0
	if has:
		sub_n = load("res://scripts/gear_logic.gd").owned_subs(id).size()
	wrap.custom_minimum_size = Vector2(0, 150 + 34 * sub_n if has else 96)
	var border = col if has else Palette.ASH_DIM
	wrap.add_theme_stylebox_override("panel", _box("card", border.lerp(Color.WHITE, 0.25)) if has else _box("quiet", Color(0.8, 0.8, 0.8)))
	var v = VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 8
	v.offset_bottom = -8
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(v)
	var title_col = Palette.ASH if has else Palette.ASH_DIM
	var head = _label("%s    %s" % [str(piece.get("name", id)).to_upper(), ContentDB.tier_name(tier).to_upper()], 30, title_col, true)
	v.add_child(head)
	if has:
		var Rules = load("res://scripts/gear_logic.gd")
		var main = _label(Rules.format_stat(str(piece.get("stat", "")), float(piece.get("value", 0))), 26, Palette.ASH, false)
		v.add_child(main)
		var subs = Rules.owned_subs(id)
		for sub in subs:
			if typeof(sub) != TYPE_DICTIONARY:
				continue
			var line = _label(Rules.format_stat(str(sub.get("stat", "")), float(sub.get("value", 0))), 24, col, false)
			v.add_child(line)
		var gset = str(piece.get("set", ""))
		if gset != "":
			var gl = _label(Rules.set_line(gset), 22, Color("fee761"), false)
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(gl)
			wrap.custom_minimum_size.y += 64
		var mark = "EQUIPPED" if equipped else "TAP TO EQUIP"
		var foot = _label(mark, 22, Palette.GOLD if equipped else Palette.ASH_DIM, true)
		v.add_child(foot)
		if not equipped:
			var hit = Button.new()
			hit.set_anchors_preset(Control.PRESET_FULL_RECT)
			hit.focus_mode = Control.FOCUS_NONE
			var empty = StyleBoxEmpty.new()
			for state in ["normal", "hover", "pressed", "focus"]:
				hit.add_theme_stylebox_override(state, empty)
			hit.pressed.connect(func(i=id):
				AudioDirector.play("ui", 0.02, 1.0)
				Game.equip_piece(i)
				_defer_refresh()
			)
			wrap.add_child(hit)
	elif bool(piece.get("unique", false)):
		var bk = str(piece.get("boss", ""))
		v.add_child(_label("Drops from the %s (stage %d)." % [str(ContentDB.kind(bk).get("name", bk)), ContentDB.boss_stage(bk)], 24, Palette.ASH_DIM, false))
	else:
		v.add_child(_label("Locked", 24, Palette.ASH_DIM, false))
	return wrap

func _forge_card() -> Control:
	var result: Dictionary = Game.last_forge
	var id = str(result.get("id", ""))
	return _piece_panel(id, str(result.get("text", "")), result.get("subs", []), false)

func _drop_card(id: String, text: String, victory: bool, title: String = "GEAR DROP") -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_fill_margins(box, 32, 80)
	root.add_child(box)
	box.add_child(_label(title, 48, Palette.GOLD, true))
	box.add_child(_piece_panel(id, text, null, true))
	var Rules = load("res://scripts/gear_logic.gd")
	var compare = _label(Rules.compare_line(id), 30, Palette.ASH, false)
	compare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(compare)
	var equip = _button("EQUIP", func():
		Game.equip_piece(id)
		_clear_drop(id)
		_defer_refresh()
	)
	equip.custom_minimum_size = Vector2(0, 110)
	box.add_child(equip)
	box.add_child(_button("KEEP", func():
		_clear_drop(id)
		_defer_refresh()
	))

## The stage drop is shown first, then the relic; clear whichever card is up.
func _clear_drop(_id: String) -> void:
	if Game.pending_drop != "":
		Game.pending_drop = ""
		Game.pending_drop_text = ""
	else:
		Game.pending_relic = ""
		Game.pending_relic_text = ""

func _piece_panel(id: String, note: String, subs_override, show_owned: bool) -> Control:
	var piece: Dictionary = ContentDB.gear_item(id)
	var tier = int(piece.get("tier", 1))
	var col = ContentDB.tier_color(tier)
	var panel = Panel.new()
	panel.custom_minimum_size = Vector2(0, 280)
	panel.add_theme_stylebox_override("panel", _box("card_gold" if tier >= 7 else "card", Color.WHITE if tier >= 7 else col.lerp(Color.WHITE, 0.35)))
	var v = VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18
	v.offset_top = 16
	v.offset_right = -18
	v.offset_bottom = -16
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var tex = ArtBank.gear_tex(id)
	if tex != null:
		var rect = TextureRect.new()
		rect.texture = tex
		rect.custom_minimum_size = Vector2(96, 96)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(rect)
	var name = _label(str(piece.get("name", id)).to_upper(), 44, col, true)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name)
	v.add_child(_label(ContentDB.tier_name(tier).to_upper(), 30, col, true))
	var Rules = load("res://scripts/gear_logic.gd")
	v.add_child(_label(Rules.format_stat(str(piece.get("stat", "")), float(piece.get("value", 0))), 30, Palette.ASH, false))
	var subs: Array = []
	if subs_override is Array:
		subs = subs_override
	else:
		subs = Rules.owned_subs(id)
	for sub in subs:
		if typeof(sub) != TYPE_DICTIONARY:
			continue
		v.add_child(_label(Rules.format_stat(str(sub.get("stat", "")), float(sub.get("value", 0))), 28, col, false))
	if note != "":
		var n = _label(note, 26, Palette.GOLD, false)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	if not show_owned:
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var eq = _button("EQUIP", func():
			Game.equip_piece(id)
			Game.last_forge = {}
			_defer_refresh()
		)
		var keep = _button("STASH", func():
			Game.last_forge = {}
			_defer_refresh()
		)
		eq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(eq)
		row.add_child(keep)
		v.add_child(row)
	return panel

class EmptySlot extends Control:
	var empty := true
	var tier_color: Color = Color("9aa0a6")
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if empty:
			var step = 24.0
			var x = 6.0
			while x < size.x - 6.0:
				draw_rect(Rect2(Vector2(x, 6), Vector2(12, 6)), Palette.ASH_DIM)
				draw_rect(Rect2(Vector2(x, size.y - 12), Vector2(12, 6)), Palette.ASH_DIM)
				x += step
			var y = 6.0
			while y < size.y - 6.0:
				draw_rect(Rect2(Vector2(6, y), Vector2(6, 12)), Palette.ASH_DIM)
				draw_rect(Rect2(Vector2(size.x - 12, y), Vector2(6, 12)), Palette.ASH_DIM)
				y += step
		else:
			var r = Rect2(Vector2(6, 6), size - Vector2(12, 12))
			draw_rect(r, Color("22171d"))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 6)), tier_color)
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - 6), Vector2(r.size.x, 6)), tier_color)
			draw_rect(Rect2(r.position, Vector2(6, r.size.y)), tier_color)
			draw_rect(Rect2(r.position + Vector2(r.size.x - 6, 0), Vector2(6, r.size.y)), tier_color)

## A hero's body for menus, with the cream rim but their own colours.
func _hero_view(hid: String, times: int) -> TextureRect:
	var tex = ArtBank.heroes.get(hid, null)
	var r = TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if tex != null:
		r.custom_minimum_size = Vector2(tex.get_width() * times, tex.get_height() * times)
		var m = ShaderMaterial.new()
		m.shader = load("res://shaders/actor.gdshader")
		m.set_shader_parameter("art_px", 6.0)
		m.set_shader_parameter("pad", 2.0)
		m.set_shader_parameter("recolor", false)
		m.set_shader_parameter("outline_color", Game.KNIGHT_OUTLINE)
		r.material = m
	return r

## Hero select. Heroes unlock by play; each brings a signature weapon and one trait.
func _heroes() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("HERO", 60, Palette.ASH, true))
	var have: Array = SaveManager.data.get("heroes", ["knight"])
	var sub = _label("%d of %d found. Heroes join you through play, never for a price." % [have.size(), ContentDB.hero_order.size()], 26, Palette.ASH_DIM, false)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var scroll = ScrollContainer.new()
	scroll.name = "HeroScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "HeroList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var cur = Game.hero_id()
	for hid in ContentDB.hero_order:
		var h: Dictionary = ContentDB.hero(str(hid))
		var open = have.has(hid)
		var wname = str(ContentDB.weapon(str(h.get("weapon", ""))).get("name", ""))
		var body = "%s: %s" % [str(h.get("trait", "")), str(h.get("desc", ""))] if open else str(h.get("unlock", "Locked"))
		var foot = ("CHOSEN" if hid == cur else "TAP TO CHOOSE") if open else "LOCKED"
		var icon: Texture2D = ArtBank.heroes.get(str(hid), null)
		var card = _card(str(h.get("name", hid)), body, foot, func(i=str(hid)):
			Game.select_hero(i)
			_defer_refresh()
		, open and hid != cur, icon if open else null, true, wname.to_upper() if open else "")
		card.name = "Hero_%s" % hid
		if not open:
			card.modulate = Color(0.62, 0.6, 0.66)
		list.add_child(card)
	list.add_child(_hero_spotlight(cur))
	box.add_child(_button("BACK", func(): Game.back_to_title()))

## Fills the space under the hero list with the chosen hero at full size. It takes whatever
## height is left and hides its contents when that is too little to read.
func _hero_spotlight(hid: String) -> Control:
	var h: Dictionary = ContentDB.hero(hid)
	var w: Dictionary = ContentDB.weapon(str(h.get("weapon", "")))
	var wrap = Control.new()
	wrap.name = "HeroSpotlight"
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner = Control.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(inner)
	var panel = Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _box("card_gold"))
	inner.add_child(panel)
	var row = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 36
	row.offset_top = 28
	row.offset_right = -36
	row.offset_bottom = -28
	row.add_theme_constant_override("separation", 30)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(row)
	var art = TextureRect.new()
	art.name = "SpotlightArt"
	art.texture = ArtBank.heroes.get(hid, null)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.size_flags_stretch_ratio = 0.8
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if hid == "knight":
		art.material = Game.paint_armor(null)
		art.material.set_shader_parameter("edge", 1000.0)
	elif art.texture != null:
		var m = ShaderMaterial.new()
		m.shader = load("res://shaders/actor.gdshader")
		m.set_shader_parameter("art_px", 6.0)
		m.set_shader_parameter("pad", 2.0)
		m.set_shader_parameter("recolor", false)
		m.set_shader_parameter("outline_color", Game.KNIGHT_OUTLINE)
		art.material = m
	row.add_child(art)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(_label("IN THE FIELD", 24, Palette.ASH_DIM, true))
	col.add_child(_label(str(h.get("name", hid)).to_upper(), 44, Color("fee761"), true))
	var title = _label(str(h.get("title", "")), 26, Palette.ASH, false)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	col.add_child(_label(str(w.get("name", "")).to_upper(), 28, Palette.EMBER, true))
	var summary = _label(str(w.get("summary", "")), 24, Palette.ASH_DIM, false)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(summary)
	var fit = func():
		inner.visible = wrap.size.y >= SPOTLIGHT_MIN_H
		summary.visible = wrap.size.y >= SPOTLIGHT_FULL_H
	wrap.resized.connect(fit)
	inner.visible = false
	return wrap

func _knight_view(state: String, times: int) -> TextureRect:
	var tex = ArtBank.knight_pair if state == "idle" and ArtBank.knight_pair != null else ArtBank.knight_frame(state, 0.0)
	var r = TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if tex != null:
		r.custom_minimum_size = Vector2(tex.get_width() * times, tex.get_height() * times)
		if state != "death":
			var m = Game.paint_armor(null)
			# the pair keeps the held sword's own steel (2 pad + 14 knight columns)
			m.set_shader_parameter("edge", 16.0 if tex == ArtBank.knight_pair else 1000.0)
			r.material = m
	return r

func _box(kind: String, tint: Color = Color.WHITE, pad_x: int = 24, pad_y: int = 14) -> StyleBox:
	var edge = 3
	if kind == "bar_frame" or kind == "plaque":
		edge = 2
	return ArtBank.ui_style(kind, edge, pad_x, pad_y, tint)

func _style_button(b: Button, kind: String) -> void:
	var normal = kind
	var pressed = kind + "_pressed"
	if kind == "selected":
		pressed = "quiet_pressed"
	if kind == "card" or kind == "card_gold":
		pressed = kind
	b.add_theme_stylebox_override("normal", _box(normal))
	b.add_theme_stylebox_override("hover", _box(normal))
	b.add_theme_stylebox_override("pressed", _box(pressed))
	b.add_theme_stylebox_override("disabled", _box("quiet", Color(0.7, 0.7, 0.7)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var dark = Color("3f2631")
	if kind == "button_primary":
		b.add_theme_color_override("font_color", Color("fff4e0"))
		b.add_theme_color_override("font_hover_color", Color("fff4e0"))
		b.add_theme_color_override("font_pressed_color", Color("fee761"))
		b.add_theme_color_override("font_outline_color", dark)
		b.add_theme_constant_override("outline_size", 12)
	elif kind == "button":
		b.add_theme_color_override("font_color", dark)
		b.add_theme_color_override("font_hover_color", dark)
		b.add_theme_color_override("font_pressed_color", dark)
	else:
		b.add_theme_color_override("font_color", Palette.ASH)
		b.add_theme_color_override("font_hover_color", Color("fee761"))
		b.add_theme_color_override("font_pressed_color", Color("fee761"))

func _primary(b: Button) -> Button:
	_style_button(b, "button_primary")
	return b

func _button(text: String, cb: Callable, quiet: bool = false) -> Button:
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 96)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_override("font", Fonts.display)
	b.add_theme_font_size_override("font_size", 32)
	b.add_theme_color_override("font_disabled_color", Palette.ASH_DIM)
	_style_button(b, "quiet")
	if quiet:
		b.custom_minimum_size = Vector2(0, 72)
		b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(func():
		AudioDirector.play("ui", 0.02, 1.05)
		cb.call()
	)
	return b

func _label(text: String, size: int, color: Color, display: bool) -> Label:
	var l = Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Fonts.display if display else Fonts.body)
	l.add_theme_font_size_override("font_size", Fonts.px(size, display))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.1, 0.05, 0.07, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 6 if display and size >= 40 else 3)
	l.add_theme_constant_override("line_spacing", -6 if not display else 0)
	return l

func _dim(alpha: float = 0.82) -> ColorRect:
	var r = ColorRect.new()
	r.color = Color(0.06, 0.035, 0.045, alpha)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r

func _fill_margins(c: Control, side: float, top: float) -> void:
	var safe = Game.safe_insets
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = max(side, safe.x)
	c.offset_right = -max(side, safe.z)
	c.offset_top = max(top, safe.y + 8.0)
	c.offset_bottom = -max(28.0, safe.w)

func _defer_refresh() -> void:
	call_deferred("refresh")

func _style_slider(s: HSlider) -> void:
	var track = _box("bar_frame", Color.WHITE, 0, 12)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.EMBER
	fill.content_margin_top = 12
	fill.content_margin_bottom = 12
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var tex: Texture2D = ArtBank.ui.get("grabber", null)
	if tex != null:
		s.add_theme_icon_override("grabber", tex)
		s.add_theme_icon_override("grabber_highlight", tex)
	s.custom_minimum_size = Vector2(0, 48)

func _unhandled_input(event: InputEvent) -> void:
	if Game.phase != Game.Phase.DRAFT:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_1 or event.physical_keycode == KEY_1:
			Game.choose(0)
		elif event.keycode == KEY_2 or event.physical_keycode == KEY_2:
			Game.choose(1)
		elif event.keycode == KEY_3 or event.physical_keycode == KEY_3:
			Game.choose(2)

## Modes. Local bests only: nothing here is shared, ranked or compared with anyone.
var endless_pick := -1

func _modes() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("MODES", 60, Palette.ASH, true))
	var sub = _label("New ways to play the circuit. Bests are kept on this phone only.", 26, Palette.ASH_DIM, false)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var scroll = ScrollContainer.new()
	scroll.name = "ModeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "ModeList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var bests: Dictionary = SaveManager.data.get("mode_best", {})
	for m in ContentDB.modes.get("modes", []):
		var id = str(m.get("id", ""))
		var open = Modes.unlocked(id)
		var panel = PanelContainer.new()
		panel.name = "Mode_%s" % id
		panel.add_theme_stylebox_override("panel", _box("card", Color.WHITE, 28, 20))
		if not open:
			panel.modulate = Color(0.62, 0.6, 0.66)
		list.add_child(panel)
		var col = VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		panel.add_child(col)
		col.add_child(_label(str(m.get("name", id)).to_upper(), 36, Palette.GOLD if open else Palette.ASH_DIM, true))
		var body = _label(str(m.get("desc", "")) if open else "LOCKED  " + str(m.get("unlock", "")), 24, Palette.ASH_DIM, false)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(body)
		if not open:
			continue
		var best_line = _mode_best_line(id, bests)
		if best_line != "":
			var bl = _label(best_line, 24, Palette.ASH, true)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(bl)
		match id:
			"endless":
				_endless_row(col, bests)
			"daily":
				var p: Dictionary = Modes.daily_today(Game.today_key())
				var mut: Dictionary = ContentDB.mutator(str(p.get("mutator", "")))
				var info = _label("TODAY  Stage %02d  %s  %s" % [int(p.get("stage", 1)), str(ContentDB.weapon(str(p.get("weapon", ""))).get("name", "")), str(mut.get("name", ""))], 24, Palette.EMBER, true)
				info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				col.add_child(info)
				if not mut.is_empty():
					var rule = _label(str(mut.get("desc", "")), 22, Palette.ASH_DIM, false)
					rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					col.add_child(rule)
				col.add_child(_mode_go("PLAY TODAY", func(): Game.start_mode("daily")))
			"bossrush":
				var q = Modes.beaten_bosses()
				var names = PackedStringArray()
				for b in q:
					names.append(str(ContentDB.kind(str(b)).get("name", b)))
				var ql = _label("%d BOSSES  %s" % [q.size(), ", ".join(names)], 22, Palette.ASH_DIM, false)
				ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				col.add_child(ql)
				col.add_child(_mode_go("START RUSH", func(): Game.start_mode("bossrush")))
			"trial":
				var tr: Dictionary = Modes.trial_of_week(Modes.week_key())
				var tl = _label("THIS WEEK  %s" % str(tr.get("name", "")).to_upper(), 26, Palette.EMBER, true)
				col.add_child(tl)
				var td = _label(str(tr.get("desc", "")), 22, Palette.ASH_DIM, false)
				td.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				col.add_child(td)
				var done: Array = []
				var rec = bests.get("trial", {})
				if typeof(rec) == TYPE_DICTIONARY and str(rec.get("week", "")) == Modes.week_key():
					done = rec.get("tiers", [])
				var row = HBoxContainer.new()
				row.add_theme_constant_override("separation", 10)
				col.add_child(row)
				var tiers: Array = ContentDB.modes.get("trial_tiers", [])
				for i in tiers.size():
					var t: Dictionary = tiers[i]
					var can = Modes.trial_tier_open(i)
					var label = "%s\n%s" % [str(t.get("name", "")).to_upper(), "DONE" if done.has(i) else ("+%d" % int(t.get("prize", 0)) if can else "ST %d" % int(t.get("stage", 0)))]
					var b = _button(label, func(k=i): Game.start_mode("trial", {"tier": k}), true)
					b.name = "Tier_%d" % i
					b.disabled = not can
					b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					b.custom_minimum_size = Vector2(0, 104)
					b.add_theme_font_size_override("font_size", 26)
					row.add_child(b)
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _mode_go(text: String, cb: Callable) -> Button:
	var b = _button(text, cb)
	b.custom_minimum_size = Vector2(0, 96)
	b.add_theme_font_size_override("font_size", 34)
	_primary(b)
	return b

func _endless_row(col: VBoxContainer, bests: Dictionary) -> void:
	var stages: Array = ContentDB.modes.get("endless", {}).get("biome_stages", [8])
	var open: Array = []
	for i in stages.size():
		if i == 0 or SaveManager.data.get("cleared_stages", []).has(int(stages[i])):
			open.append(i)
	if endless_pick < 0 or not open.has(endless_pick):
		endless_pick = int(open[open.size() - 1])
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	for i in stages.size():
		var bio: Dictionary = ContentDB.biome_for_stage(int(stages[i]))
		var b = _button(str(bio.get("name", "Ash")).to_upper(), func(k=i):
			endless_pick = k
			_defer_refresh(), true)
		b.name = "Biome_%d" % i
		b.disabled = not open.has(i)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 76)
		b.add_theme_font_size_override("font_size", 22)
		if i == endless_pick:
			_style_button(b, "selected")
		grid.add_child(b)
	var e = bests.get("endless", {})
	var key = str(int(stages[endless_pick]))
	var here = float(e.get(key, 0.0)) if typeof(e) == TYPE_DICTIONARY else 0.0
	col.add_child(_mode_go("ENTER  " + ("BEST %s" % _clock(here) if here > 0.0 else "NO BEST YET"), func(): Game.start_mode("endless", {"biome": endless_pick})))

func _mode_best_line(id: String, bests: Dictionary) -> String:
	match id:
		"endless":
			var e = bests.get("endless", {})
			var top = 0.0
			if typeof(e) == TYPE_DICTIONARY:
				for k in e:
					top = maxf(top, float(e[k]))
			return "LONGEST %s   MOST BOSSES %d" % [_clock(top), int(bests.get("endless_bosses", 0))] if top > 0.0 else ""
		"daily":
			var d = bests.get("daily", {})
			var rec = d.get(Game.today_key(), {}) if typeof(d) == TYPE_DICTIONARY else {}
			if rec.is_empty():
				return ""
			return "TODAY BEST %d%s" % [int(rec.get("best", 0)), "   CLEARED" if bool(rec.get("cleared", false)) else ""]
		"bossrush":
			var b = bests.get("bossrush", {})
			if typeof(b) != TYPE_DICTIONARY or int(b.get("most", 0)) <= 0:
				return ""
			var n = Modes.beaten_bosses().size()
			var t = float(b.get(str(n), 0.0))
			return "MOST BOSSES %d%s" % [int(b.most), ("   FASTEST %s" % _clock(t)) if t > 0.0 else ""]
		"trial":
			var c = int(bests.get("trial_clears", 0))
			return "TIERS CLEARED %d" % c if c > 0 else ""
	return ""

## Quests finished, feats earned and day rewards from the last run, for the end screen.
func _meta_lines() -> String:
	var r: Dictionary = Game.meta_result
	if r.is_empty():
		return ""
	var lines = PackedStringArray()
	for q in r.get("quests", []):
		lines.append("QUEST DONE  %s  +%d ASH" % [str(q.desc) % int(q.need), int(q.ash)])
	for fid in r.get("feats", []):
		var f: Dictionary = Meta.feat(str(fid))
		lines.append("FEAT  %s  -  %s" % [str(f.get("name", fid)).to_upper(), Meta.reward_text(f.get("reward", {}))])
	for d in r.get("days", []):
		lines.append("DAY %d  -  %s" % [int(d.day), Meta.reward_text(d.reward)])
	if lines.size() > 4:
		var more = lines.size() - 3
		lines = lines.slice(0, 3)
		lines.append("+%d more in the JOURNAL" % more)
	return "\n".join(lines)

var journal_tab := "feats"

func _journal() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("JOURNAL", 60, Palette.ASH, true))
	var tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	for pair in [["feats", "FEATS"], ["quests", "QUESTS"], ["codex", "CODEX"], ["runs", "RUNS"]]:
		var b = _button(pair[1], func(k=pair[0]):
			journal_tab = k
			_defer_refresh(), true)
		b.name = "Tab_%s" % pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 84)
		b.add_theme_font_size_override("font_size", 28)
		if journal_tab == pair[0]:
			_style_button(b, "selected")
		tabs.add_child(b)
	var scroll = ScrollContainer.new()
	scroll.name = "JournalScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "JournalList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	match journal_tab:
		"feats":
			_journal_feats(list)
		"quests":
			_journal_quests(list)
		"codex":
			_journal_codex(list)
		"runs":
			_journal_runs(list)
	box.add_child(_button("BACK", func(): Game.back_to_title()))

func _row_panel(title: String, body: String, right: String, done: bool, icon: Texture2D = null) -> PanelContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("card_gold" if done else "card", Color.WHITE, 22, 14))
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	p.add_child(row)
	if icon != null:
		var ic = TextureRect.new()
		ic.texture = icon
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(96, 96)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	col.add_child(_label(title, 28, Palette.GOLD if done else Palette.ASH, true))
	if body != "":
		var b = _label(body, 24, Palette.ASH_DIM, false)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(b)
	if right != "":
		var r = _label(right, 24, Palette.GOOD if done else Palette.ASH_DIM, true)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(r)
	if not done:
		p.modulate = Color(0.86, 0.84, 0.88)
	return p

func _journal_feats(list: VBoxContainer) -> void:
	var m = Meta.data()
	var all: Array = ContentDB.meta.get("achievements", [])
	var sub = _label("%d of %d feats. Each one gives a title or a look, never power." % [m.feats.size(), all.size()], 24, Palette.ASH_DIM, false)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(sub)
	# Title picker: cycles through earned titles (and none).
	var opts: Array = [""] + m.titles
	var cur = opts.find(str(m.title))
	var pick = _button("TITLE  %s" % (str(m.title).to_upper() if str(m.title) != "" else "NONE"), func():
		Meta.set_title(str(opts[(maxi(0, cur) + 1) % opts.size()]))
		_defer_refresh(), true)
	pick.name = "TitlePick"
	pick.custom_minimum_size = Vector2(0, 84)
	pick.disabled = m.titles.is_empty()
	list.add_child(pick)
	var done_first: Array = []
	var todo: Array = []
	for a in all:
		(done_first if m.feats.has(str(a.id)) else todo).append(a)
	for a in done_first + todo:
		var done = m.feats.has(str(a.id))
		var prog = ""
		if not done:
			prog = "%s / %s" % [_short(Meta.stat(str(a.stat)), str(a.stat)), _short(float(a.need), str(a.stat))]
		var row = _row_panel(str(a.name).to_upper(), "%s  %s" % [str(a.desc), Meta.reward_text(a.reward)], "DONE" if done else prog, done)
		row.name = "Feat_%s" % str(a.id)
		list.add_child(row)

func _short(v: float, st: String) -> String:
	if st == "endless_best":
		return _clock(minf(v, 359999.0))
	var n = int(minf(v, 1.0e9))
	if n >= 10000:
		return "%dk" % int(n / 1000)
	return str(n)

func _journal_quests(list: VBoxContainer) -> void:
	var m = Meta.data()
	list.add_child(_label("TODAY", 32, Palette.ASH, true))
	var q = Meta.quests_today(Game.today_key())
	for e in q:
		var d: Dictionary = Meta.quest_def(str(e.id))
		var row = _row_panel(str(d.desc) % int(d.need), "+%d ash" % int(d.ash), "DONE" if bool(e.done) else "%d / %d" % [int(e.prog), int(d.need)], bool(e.done))
		row.name = "Quest_%s" % str(e.id)
		list.add_child(row)
	var note = _label("Three new quests each day. Ash is added the moment a quest is done. Unfinished quests simply go; nothing is lost.", 22, Palette.ASH_DIM, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	list.add_child(_spacer(8))
	list.add_child(_label("DAYS AT THE CIRCUIT  %d" % int(m.days), 32, Palette.ASH, true))
	var dn = _label("Every day you play counts. Missing a day never resets it.", 22, Palette.ASH_DIM, false)
	dn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(dn)
	for d in ContentDB.meta.get("days", []):
		var got = int(m.days) >= int(d.day)
		var row = _row_panel("DAY %d" % int(d.day), Meta.reward_text(d.reward), "EARNED" if got else "", got)
		row.name = "Day_%d" % int(d.day)
		list.add_child(row)

func _journal_codex(list: VBoxContainer) -> void:
	var seen: Dictionary = SaveManager.data.get("codex_seen", {})
	var kills: Dictionary = SaveManager.data.get("codex_kills", {})
	var lore: Dictionary = ContentDB.meta.get("codex_lore", {})
	var n = 0
	for k in ContentDB.kind_order:
		if seen.has(str(k)):
			n += 1
	list.add_child(_label("%d of %d foes seen" % [n, ContentDB.kind_order.size()], 26, Palette.ASH_DIM, false))
	for group in [["FOES", false], ["BOSSES", true]]:
		list.add_child(_label(group[0], 32, Palette.ASH, true))
		for k in ContentDB.kind_order:
			var kind = str(k)
			if ContentDB.is_boss(kind) != group[1]:
				continue
			var spec: Dictionary = ContentDB.kind(kind)
			var known = seen.has(kind)
			var text = str(spec.get("blurb", lore.get(kind, ""))) if known else "Not met yet."
			var row = _row_panel(str(spec.get("name", kind)).to_upper() if known else "???", text, ("%d slain" % int(kills.get(kind, 0))) if known else "", known, ArtBank.foe(kind) if known else null)
			row.name = "Codex_%s" % kind
			list.add_child(row)
	list.add_child(_label("MARKS", 32, Palette.ASH, true))
	var ak: Dictionary = SaveManager.data.get("affix_kills", {})
	for aid in ContentDB.affix_ids():
		var ax: Dictionary = ContentDB.affix(str(aid))
		var c = int(ak.get(str(aid), 0))
		list.add_child(_row_panel(str(ax.get("name", aid)).to_upper(), str(ax.get("blurb", "")), "%d slain" % c, c > 0))

func _journal_runs(list: VBoxContainer) -> void:
	var h: Array = Meta.data().history
	if h.is_empty():
		list.add_child(_label("No runs yet. Your last %d runs will be listed here." % int(ContentDB.meta.get("history_keep", 20)), 24, Palette.ASH_DIM, false))
		return
	var i = h.size() - 1
	while i >= 0:
		var e: Dictionary = h[i]
		var where = "STAGE %02d" % int(e.s) if str(e.m) == "campaign" else str(Modes.info(str(e.m)).get("name", e.m)).to_upper()
		var hero_name = str(ContentDB.hero(str(e.h)).get("name", e.h))
		var wname = str(ContentDB.weapon(str(e.wp)).get("name", e.wp))
		var body = "%s  -  %s, %s\n%s  %d foes  %d score  +%d ash%s" % [str(e.d), hero_name, wname, _clock(float(e.t)), int(e.k), int(e.sc), int(e.a), ("  %d bosses" % int(e.b)) if int(e.b) > 0 else ""]
		var row = _row_panel(where, body, "WON" if bool(e.w) else "FELL", bool(e.w))
		row.name = "Run_%d" % i
		list.add_child(row)
		i -= 1

## Ash Shrine: a long ash sink for when the tree is full. Utility only, never damage.
func _shrine() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("ASH SHRINE", 60, Palette.ASH, true))
	var sub = _label("Offer ash for small, lasting gifts. Never damage, never health.", 26, Palette.ASH_DIM, false)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var ash = _label("ASH  %d" % int(SaveManager.data.ash), 40, Color("fee761"), true)
	ash.name = "ShrineAsh"
	box.add_child(ash)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "ShrineList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var cap = int(ContentDB.meta.get("shrine_ranks", 10))
	for tr in ContentDB.meta.get("shrine", []):
		var id = str(tr.id)
		var r = Meta.shrine_rank(id)
		var p = PanelContainer.new()
		p.name = "Shrine_%s" % id
		p.add_theme_stylebox_override("panel", _box("card_gold" if r >= cap else "card", Color.WHITE, 26, 18))
		list.add_child(p)
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		p.add_child(row)
		var col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_label("%s  %d/%d" % [str(tr.name).to_upper(), r, cap], 30, Palette.GOLD, true))
		var per = float(tr.per)
		var total = ("+%d%%" % int(round(per * r * 100.0))) if per < 1.0 else ("+%d" % int(per * r))
		var d = _label("%s  Now %s." % [str(tr.desc), total], 22, Palette.ASH_DIM, false)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(d)
		var bar = ProgressBar.new()
		bar.max_value = cap
		bar.value = r
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		col.add_child(bar)
		var cost = Meta.shrine_cost(r)
		var b = _button("FULL" if r >= cap else "%d" % cost, func(k=id):
			Game.try_shrine(k)
			_defer_refresh(), true)
		b.name = "Offer_%s" % id
		b.custom_minimum_size = Vector2(190, 96)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.disabled = r >= cap or int(SaveManager.data.ash) < cost
		if not b.disabled:
			_primary(b)
		row.add_child(b)
	box.add_child(_button("BACK", func(): Game.back_to_title()))

## Pause overlay.
func _paused() -> void:
	root.add_child(_dim(0.72))
	var box = VBoxContainer.new()
	box.name = "PauseBox"
	box.add_theme_constant_override("separation", 18)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill_margins(box, 120, 100)
	root.add_child(box)
	var head = _label("PAUSED", 96, Palette.ASH, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var where = "STAGE %02d" % Game.stage_id if Game.mode == "campaign" else str(Modes.info(Game.mode).get("name", "")).to_upper()
	var sub = _label("%s   %s" % [where, _clock(Game.time_alive)], 32, Palette.ASH_DIM, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(_spacer(20))
	var go = _button("RESUME", func(): Game.resume())
	go.name = "Resume"
	go.add_theme_font_size_override("font_size", 56)
	go.custom_minimum_size = Vector2(640, 150)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_primary(go)
	box.add_child(go)
	var quit = _button("GIVE UP", func(): Game.give_up(), true)
	quit.name = "GiveUp"
	quit.custom_minimum_size = Vector2(420, 96)
	quit.add_theme_font_size_override("font_size", 32)
	quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(quit)
	var note = _label("Giving up ends the run. You keep its ash.", 24, Palette.ASH_DIM, false)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)

var account_tab := "signin"
var account_ident_text := ""
var account_pass_text := ""
var account_code_text := ""
var account_feedback := ""
var account_feedback_good := true
var pending_play_stage := 0
var account_delete_confirm := false

func _finish_account_and_maybe_play() -> void:
	if pending_play_stage > 0:
		var st := pending_play_stage
		pending_play_stage = 0
		Game.begin_stage(st)
	else:
		_defer_refresh()

func _style_input(le: LineEdit) -> void:
	le.add_theme_font_override("font", Fonts.body)
	le.add_theme_font_size_override("font_size", Fonts.px(28, false))
	le.add_theme_color_override("font_color", Palette.ASH)
	le.add_theme_color_override("font_placeholder_color", Palette.ASH_DIM)
	le.add_theme_stylebox_override("normal", _box("card", Color.WHITE, 20, 14))
	le.add_theme_stylebox_override("focus", _box("selected", Color.WHITE, 20, 14))
	le.custom_minimum_size = Vector2(0, 82)

func _account() -> void:
	root.add_child(_dim())
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_fill_margins(box, 36, 40)
	root.add_child(box)
	box.add_child(_label("ACCOUNT & CLOUD SAVE", 52, Palette.ASH, true))
	var sub = _label("Sign in with an Ash Circuit account, Sign in with Apple, or Google to keep your progress backed up across devices, or play offline as Guest.", 24, Palette.ASH_DIM, false)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var scroll = ScrollContainer.new()
	scroll.name = "AccountScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.name = "AccountList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var status_card = PanelContainer.new()
	status_card.name = "AccountStatusCard"
	var signed_in := AuthService != null and AuthService.is_signed_in()
	status_card.add_theme_stylebox_override("panel", _box("card_gold" if signed_in else "card", Color.WHITE, 24, 16))
	list.add_child(status_card)
	var scol = VBoxContainer.new()
	scol.add_theme_constant_override("separation", 6)
	status_card.add_child(scol)
	var st_title = "SIGNED IN" if signed_in else ("GUEST MODE" if (AuthService != null and AuthService.is_guest()) else "LOCAL DEVICE SAVE")
	scol.add_child(_label(st_title, 28, Palette.GOLD if signed_in else Palette.ASH, true))
	var st_desc = _label(AuthService.status_summary() if AuthService != null else "Progress is saved on this device.", 24, Palette.ASH_DIM, false)
	st_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scol.add_child(st_desc)
	var save_summary = _label("Cleared stages: %d / %d   ·   Ash: %d   ·   Best score: %d" % [SaveManager.data.cleared_stages.size(), ContentDB.stage_count(), int(SaveManager.data.ash), int(SaveManager.data.best_score)], 22, Palette.GOOD, false)
	save_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scol.add_child(save_summary)
	if account_feedback != "":
		var fb = _label(account_feedback, 24, Palette.GOOD if account_feedback_good else Palette.DANGER, false)
		fb.name = "AccountFeedback"
		fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(fb)
	var tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	list.add_child(tabs)
	for pair in [["signin", "SIGN IN"], ["signup", "CREATE ACCOUNT"]]:
		var tb = _button(pair[1], func(k=pair[0]):
			account_tab = k
			account_feedback = ""
			_defer_refresh(), true)
		tb.name = "AuthTab_%s" % pair[0]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 82)
		tb.add_theme_font_size_override("font_size", 28)
		if account_tab == pair[0]:
			_style_button(tb, "selected")
		tabs.add_child(tb)
	var form_card = PanelContainer.new()
	form_card.add_theme_stylebox_override("panel", _box("card", Color.WHITE, 24, 18))
	list.add_child(form_card)
	var fcol = VBoxContainer.new()
	fcol.add_theme_constant_override("separation", 10)
	form_card.add_child(fcol)
	fcol.add_child(_label("EMAIL OR USERNAME", 24, Palette.ASH, true))
	var id_input = LineEdit.new()
	id_input.name = "IdentifierInput"
	id_input.placeholder_text = "knight@example.com or username"
	id_input.text = account_ident_text
	_style_input(id_input)
	id_input.text_changed.connect(func(t: String): account_ident_text = t)
	fcol.add_child(id_input)
	fcol.add_child(_label("PASSWORD", 24, Palette.ASH, true))
	var pw_input = LineEdit.new()
	pw_input.name = "PasswordInput"
	pw_input.placeholder_text = "At least 6 characters"
	pw_input.secret = true
	pw_input.text = account_pass_text
	_style_input(pw_input)
	pw_input.text_changed.connect(func(t: String): account_pass_text = t)
	fcol.add_child(pw_input)
	var submit_label = "SIGN IN" if account_tab == "signin" else "CREATE ACCOUNT"
	var submit_btn = _button(submit_label, func():
		if AuthService == null:
			return
		var r: Dictionary = AuthService.sign_in_account(id_input.text, pw_input.text) if account_tab == "signin" else AuthService.register_account(id_input.text, pw_input.text)
		account_feedback = str(r.get("message", ""))
		account_feedback_good = bool(r.get("ok", false))
		if account_feedback_good:
			account_pass_text = ""
			_finish_account_and_maybe_play()
		else:
			_defer_refresh()
	)
	submit_btn.name = "SubmitAuthButton"
	_primary(submit_btn)
	fcol.add_child(submit_btn)
	var apple_btn = _button("SIGN IN WITH APPLE", func():
		if AuthService == null:
			return
		var r: Dictionary = AuthService.sign_in_with_apple(id_input.text)
		account_feedback = str(r.get("message", ""))
		account_feedback_good = bool(r.get("ok", false))
		_finish_account_and_maybe_play()
	)
	apple_btn.name = "AppleSignInButton"
	_style_button(apple_btn, "selected")
	list.add_child(apple_btn)
	var google_btn = _button("CONTINUE WITH GOOGLE", func():
		if AuthService == null:
			return
		var r: Dictionary = AuthService.continue_with_google(id_input.text)
		account_feedback = str(r.get("message", ""))
		account_feedback_good = bool(r.get("ok", false))
		_finish_account_and_maybe_play()
	)
	google_btn.name = "GoogleSignInButton"
	_style_button(google_btn, "selected")
	list.add_child(google_btn)
	var guest_row = HBoxContainer.new()
	guest_row.add_theme_constant_override("separation", 10)
	list.add_child(guest_row)
	var guest_btn = _button("PLAY AS GUEST", func():
		if AuthService != null:
			var r: Dictionary = AuthService.play_as_guest()
			account_feedback = str(r.get("message", ""))
			account_feedback_good = true
		if pending_play_stage > 0:
			var st := pending_play_stage
			pending_play_stage = 0
			Game.begin_stage(st)
		else:
			Game.back_to_title()
	, true)
	guest_btn.name = "PlayAsGuestButton"
	guest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guest_btn.custom_minimum_size = Vector2(0, 86)
	guest_row.add_child(guest_btn)
	var sync_btn = _button("SYNC NOW", func():
		if AuthService != null:
			var r: Dictionary = AuthService.sync_now()
			account_feedback = str(r.get("message", ""))
			account_feedback_good = bool(r.get("ok", false))
			_defer_refresh()
	, true)
	sync_btn.name = "SyncNowButton"
	sync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sync_btn.custom_minimum_size = Vector2(0, 86)
	guest_row.add_child(sync_btn)
	if signed_in:
		var out_btn = _button("SIGN OUT", func():
			account_delete_confirm = false
			var r: Dictionary = AuthService.sign_out()
			account_feedback = str(r.get("message", ""))
			account_feedback_good = true
			_defer_refresh()
		, true)
		out_btn.name = "SignOutButton"
		out_btn.custom_minimum_size = Vector2(0, 82)
		list.add_child(out_btn)
		if not account_delete_confirm:
			var del_btn = _button("DELETE ACCOUNT", func():
				account_delete_confirm = true
				account_feedback = "Tap CONFIRM DELETE ACCOUNT below to permanently delete your account and cloud save."
				account_feedback_good = false
				_defer_refresh()
			, true)
			del_btn.name = "DeleteAccountButton"
			del_btn.custom_minimum_size = Vector2(0, 82)
			list.add_child(del_btn)
		else:
			var del_row = HBoxContainer.new()
			del_row.add_theme_constant_override("separation", 10)
			list.add_child(del_row)
			var conf_btn = _button("CONFIRM DELETE ACCOUNT", func():
				account_delete_confirm = false
				var r: Dictionary = AuthService.delete_account()
				account_feedback = str(r.get("message", ""))
				account_feedback_good = bool(r.get("ok", false))
				_defer_refresh()
			, true)
			conf_btn.name = "ConfirmDeleteAccountButton"
			conf_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			conf_btn.custom_minimum_size = Vector2(0, 82)
			del_row.add_child(conf_btn)
			var canc_btn = _button("CANCEL", func():
				account_delete_confirm = false
				account_feedback = ""
				_defer_refresh()
			, true)
			canc_btn.name = "CancelDeleteAccountButton"
			canc_btn.custom_minimum_size = Vector2(180, 82)
			del_row.add_child(canc_btn)
	var xfer_card = PanelContainer.new()
	xfer_card.add_theme_stylebox_override("panel", _box("card", Color.WHITE, 24, 16))
	list.add_child(xfer_card)
	var xcol = VBoxContainer.new()
	xcol.add_theme_constant_override("separation", 8)
	xfer_card.add_child(xcol)
	xcol.add_child(_label("TRANSFER CODE BACKUP", 26, Palette.GOLD, true))
	var xdesc = _label("Move your save to another phone at any time with a portable save code.", 22, Palette.ASH_DIM, false)
	xdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	xcol.add_child(xdesc)
	var code_input = LineEdit.new()
	code_input.name = "TransferCodeInput"
	code_input.placeholder_text = "Paste ASH1:... transfer code here"
	code_input.text = account_code_text
	_style_input(code_input)
	code_input.text_changed.connect(func(t: String): account_code_text = t)
	xcol.add_child(code_input)
	var xrow = HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 10)
	xcol.add_child(xrow)
	var copy_btn = _button("COPY CODE", func():
		if AuthService == null:
			return
		var code := AuthService.export_transfer_code()
		account_code_text = code
		DisplayServer.clipboard_set(code)
		account_feedback = "Save transfer code copied to clipboard."
		account_feedback_good = true
		_defer_refresh()
	, true)
	copy_btn.name = "CopyCodeButton"
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.custom_minimum_size = Vector2(0, 82)
	xrow.add_child(copy_btn)
	var import_btn = _button("IMPORT CODE", func():
		if AuthService == null:
			return
		var r: Dictionary = AuthService.import_transfer_code(code_input.text)
		account_feedback = str(r.get("message", ""))
		account_feedback_good = bool(r.get("ok", false))
		_defer_refresh()
	, true)
	import_btn.name = "ImportCodeButton"
	import_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_btn.custom_minimum_size = Vector2(0, 82)
	xrow.add_child(import_btn)
	box.add_child(_button("BACK", func():
		pending_play_stage = 0
		Game.back_to_title()
	))
