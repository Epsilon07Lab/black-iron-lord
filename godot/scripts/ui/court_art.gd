extends RefCounted
## 角色、宫廷纪事与科技图集。图案只由已有 ID、种族和专长决定，不消耗战役随机数。
const PORTRAITS := preload("res://assets/illuminated/court_portraits.png")
const OFFICERS := preload("res://assets/illuminated/court_officers.png")
const ROSTER := preload("res://assets/illuminated/court_roster.png")
const SCENES := preload("res://assets/illuminated/court_scenes.png")
const ANNALS := preload("res://assets/illuminated/court_annals.png")
const PETITIONS := preload("res://assets/illuminated/court_petitions.png")
const OMENS := preload("res://assets/illuminated/court_omens.png")
const SCENE_PAGES := [SCENES, ANNALS, PETITIONS, OMENS]
const CIVIC := preload("res://assets/illuminated/court_civic.png")
const INDUSTRY := preload("res://assets/illuminated/court_industry.png")
const WAR := preload("res://assets/illuminated/court_war.png")

const RACES := ["human", "elf", "giant", "undead", "goblin", "vampire"]
const CHARACTER_PORTRAITS := {
	"egg_char_apxia": "res://assets/portraits/apxia.png",
	"egg_char_yusang": "res://assets/portraits/yusang.png",
	"egg_char_xiaolin": "res://assets/portraits/xiaolin.png",
	"egg_char_four_spirits": "res://assets/portraits/four_spirits.png",
}
const CHARACTERS := [
	"tavern_steward_aldwyn", "tavern_steward_lissel", "tavern_steward_elena", "tavern_steward_margaret", "tavern_general_walter",
	"tavern_general_grigor", "tavern_general_sebastian", "tavern_general_orlando", "tavern_engineer_grim", "tavern_engineer_borin",
	"tavern_merchant_viktor", "tavern_merchant_nix", "tavern_priest_avril", "tavern_priest_oswin", "tavern_priest_scarlet",
	"evt_char_karl_ironoath", "evt_char_cedric_greyrose", "hid_char_loran_brokenkey", "hid_char_vera_nightneedle", "egg_char_apxia",
	"egg_char_aleketr", "egg_char_yusang", "egg_char_suethekitten",
]
const SOCIAL := [
	"household_registry", "trade_contracts", "academia", "homestead_plots", "market_stalls",
	"civil_service", "public_education", "securities", "customs_union", "harbor_pilotage",
	"local_autonomy", "public_health", "company_law", "clearing_house", "lending_library",
	"labor_law", "provincial_councils", "cadastral_atlas", "public_petitions", "joint_ventures",
]
const PRODUCTION := [
	"crop_rotation", "coal_mining", "alchemy", "forest_rotation", "stone_splitting",
	"horse_breeding", "blast_furnace", "mithril_smelting", "arcane_studies", "ore_sorting",
	"mechanics", "rune_carving", "beast_taming", "heat_recovery", "crystal_recovery",
	"black_iron_armor", "steam_power", "arcane_aviation", "pit_drainage", "assembly_line",
	"seasonal_runes",
]
const MILITARY := [
	"militia_drill", "conscription", "shield_wall", "range_drill", "field_rations",
	"standing_army", "volley_fire", "cannon_casting", "bastions", "line_advance",
	"jager_tactics", "light_carriage", "general_staff", "ballistics", "spell_volley",
	"entrenchment", "canister_shot", "siege_shell", "aerial_escort", "palace_guard",
]
const METRICS := {"influence":21, "construction":22, "territory":23, "decree":24}

# 按图集从左向右、从上往下排列。前三页各九幅，末页两列三行。
enum Scene {
	FIELD, FORGE, PORT, COURT, TREATY, RUIN, BATTLE, NAVAL, RAID,
	DROUGHT, SNOW, MINE, STRANGER, PLOT, CAMP, MONASTERY, DRAGON, CASTLE,
	SPICE_SHIP, CARAVAN, STONE_DOOR, ARREARS, PETITION, OATH, EMBASSIES, GOVERNORS, PRIVY_COUNCIL,
	ECLIPSE, RAVEN, KEY, STELE, RIFT, EXCHANGE,
}
const EVENT_SCENES := {
	"evt_spring_sowing":Scene.FIELD, "evt_summer_irrigation":Scene.DROUGHT, "evt_autumn_harvest":Scene.FIELD,
	"evt_winter_snowstorm":Scene.SNOW, "evt_winter_army_food":Scene.CAMP,
	"evt_iron_mine_deep_vein":Scene.MINE, "evt_gold_mine_placer":Scene.MINE, "evt_silver_mine_dispute":Scene.MINE,
	"evt_mana_crystal_flux":Scene.MINE, "evt_forge_weapon_surge":Scene.FORGE, "evt_alchemy_breakthrough":Scene.RUIN,
	"evt_workshop_tool_order":Scene.FORGE, "evt_border_bandits":Scene.RAID,
	"evt_general_loyalty":Scene.STRANGER, "evt_assassination_plot":Scene.PLOT, "evt_exiled_noble":Scene.STRANGER,
	"evt_dusk_monastery":Scene.MONASTERY, "evt_blood_cult":Scene.PLOT, "evt_empire_vassal_tribute":Scene.TREATY,
	"evt_empire_legion_triumph":Scene.CASTLE, "evt_empire_hegemony_omen":Scene.RAID,
	"hid_split_ring_whisper":Scene.PLOT, "hid_iron_cross_foundry":Scene.FORGE, "hid_solomon_oath":Scene.RUIN,
	"hid_witch_needle_letter":Scene.PLOT, "hid_dusk_vigil_trial":Scene.MONASTERY, "hid_black_iron_echo":Scene.FORGE,
	"hid_livihid_envoy":Scene.DRAGON, "egg_apxs_apxia_starlight":Scene.FORGE, "egg_aleketr_dragon_watcher":Scene.DRAGON,
	"egg_yusang_three_agents":Scene.FORGE, "egg_suethekitten_white_fox":Scene.SNOW, "egg_xiaolin_snow_shrine":Scene.SNOW, "egg_four_spirits_council":Scene.COURT,
	"evt_spice_estate_caravan":Scene.SPICE_SHIP, "evt_goblin_caravan":Scene.CARAVAN, "evt_ancient_ruins":Scene.STONE_DOOR,
	"evt_mercenary_unpaid":Scene.ARREARS, "evt_regional_petition":Scene.PETITION, "evt_duke_feudal_council":Scene.OATH,
	"evt_king_recognition":Scene.EMBASSIES, "evt_empire_governor_autonomy":Scene.GOVERNORS, "evt_empire_privy_council":Scene.PRIVY_COUNCIL,
	"hid_five_fingers_eclipse":Scene.ECLIPSE, "hid_raven_rubbing":Scene.RAVEN, "hid_hidden_archive_key":Scene.KEY,
	"hid_frost_migration_stele":Scene.STELE, "hid_crimson_rift_fog":Scene.RIFT, "evt_exchange_leverage_temptation":Scene.EXCHANGE,
}
const CATEGORIES := {
	"economy":Scene.PORT, "military":Scene.CAMP, "world":Scene.RUIN,
	"politics":Scene.COURT, "diplomacy":Scene.TREATY, "empire":Scene.COURT,
}
const REPORTS := {"naval":Scene.NAVAL, "raid":Scene.RAID, "occupation":Scene.CASTLE, "battle":Scene.BATTLE}

static var _regions := {}


static func _cell(sheet: Texture2D, columns: int, rows: int, index: int) -> AtlasTexture:
	var page: Dictionary = _regions.get_or_add(sheet, {})
	if not page.has(index):
		var cell := sheet.get_size() / Vector2(columns, rows)
		var pos := cell * Vector2(index % columns, floori(float(index) / columns))
		var part := AtlasTexture.new()
		part.atlas = sheet
		part.region = Rect2(pos, cell).grow(-cell.y * 0.022)
		part.filter_clip = true
		page[index] = part
	return page[index]


static func _picture(texture: Texture2D, width: int) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.custom_minimum_size = Vector2(width, roundf(width * texture.get_height() / float(texture.get_width())))
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


static func court(race: String, envoy: bool, width: int) -> TextureRect:
	var column := maxi(0, RACES.find(race))
	var row := 1 if envoy else 0
	if column >= 4:
		return _picture(_cell(OFFICERS, 5, 4, (column - 4) * 3 + row), width)
	return _picture(_cell(PORTRAITS, 4, 4, row * 4 + column), width)


static func character(person: Dictionary, width: int) -> TextureRect:
	var cid := str(person.get("id", ""))
	if CHARACTER_PORTRAITS.has(cid):
		var path := str(CHARACTER_PORTRAITS[cid])
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				return _picture(tex, width)
	var index := CHARACTERS.find(cid)
	if index >= 0:
		return _picture(_cell(ROSTER, 5, 5, index), width)
	var race := str(person.get("race", "human"))
	if person.get("role") != "general":
		return court(race, true, width)
	var column := maxi(0, RACES.find(race))
	if column >= 4:
		return _picture(_cell(OFFICERS, 5, 4, 2 if column == 4 else 9), width)
	return _picture(_cell(PORTRAITS, 4, 4, 8 + column), width)


static func admiral(race: String, specialty: String) -> AtlasTexture:
	var column := maxi(0, RACES.find(race))
	if column >= 4:
		return _cell(OFFICERS, 5, 4, 14 if column == 4 else 19)
	if specialty == "gunnery":
		return _cell(PORTRAITS, 4, 4, 12 + column)
	return _cell(OFFICERS, 5, 4, (10 if specialty == "boarding" else 15) + column)


static func admiral_row(parent: Container, race: String, specialty: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	row.add_child(_picture(admiral(race, specialty), 40))
	return row


static func scene(index: int, width: int) -> TextureRect:
	var page: Texture2D = SCENE_PAGES[floori(index / 9.0)]
	return _picture(_cell(page, 2 if page == OMENS else 3, 3, index % 9), width)


static func event_scene(event: Dictionary) -> TextureRect:
	var category: int = CATEGORIES.get(event.get("category", ""), Scene.COURT)
	return scene(EVENT_SCENES.get(event.get("id", ""), category), 120)


static func metric(key: String, width := 18) -> TextureRect:
	return _picture(_cell(INDUSTRY, 5, 5, METRICS[key]), width)


static func tech(id: String, width: int) -> TextureRect:
	if id in SOCIAL:
		return _picture(_cell(CIVIC, 5, 4, SOCIAL.find(id)), width)
	if id in PRODUCTION:
		return _picture(_cell(INDUSTRY, 5, 5, PRODUCTION.find(id)), width)
	if id in MILITARY:
		return _picture(_cell(WAR, 5, 4, MILITARY.find(id)), width)
	return null
