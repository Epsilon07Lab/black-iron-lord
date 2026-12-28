class_name WorldLore
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 大世界世界观文案库
# 由 0.2.x 版本 1:1 移植（Godot 4.7.2-stable 标准版 GDScript）
# ============================================================================

const _BASE_RACE_LORE: Dictionary = {
  "human": {
    "id": "human",
    "name": "人类",
    "subtitle": "圣格里恩的封建子民 · 黑铁工业的先驱",
    "summary": "人类寿命短暂却善建制度，聚居圣格里恩东南平原与沿海城邦。圣加兰黄昏后，他们从以续亚的秩序之塔到弗利茨的飞艇工坊，以栓动步枪、抑魔矿石与加兰语行政体系接替旧约、把第四纪元推入黑铁时代；农商工税均衡，唯独少有人问过，矿道深处不锈的古加兰镇钉原本锁着什么。",
    "strengths": [
      "全岗位劳效均衡，拓荒、补员与填补新建区块最快",
      "商业收益 +15%，农商工税底盘稳固",
      "兵种树最全，最擅规模列装栓动步枪、猎魔武装与禁魔护甲"
    ],
    "weaknesses": [
      "个体寿命与体魄平庸，核心名臣易衰老更替",
      "正面肉搏巨兽种族战损偏高，需借工业与外交换取优势"
    ],
    "defaultManor": "灰杉庄园",
    "defaultLord": "阿德里安",
    "defaultHeir": "埃德蒙",
    "specialUnitName": "黑铁线列步枪团",
    "specialUnitDesc": "列装栓动步枪与抑魔弹头的近代线列步兵团，齐射火力冠绝北陆；据守要塞或结成横阵时，足以令重甲与施法者止步。"
  },
  "elf": {
    "id": "elf",
    "name": "精灵",
    "subtitle": "精灵之森的月影守望者 · 长寿精锐与自然魔法",
    "summary": "精灵之森不临海，以长老院与树精共生维系千年林海；海雅娜的永恒古树、晨露城的草药温室与月坠湖的水镜回廊，皆是圣加兰黄昏后残存的自然奇迹。长老院曾与圣加兰、天空之城利维希德共签白银灰约，亦曾与南迁前的泰坦巨人结下长冬血仇；精灵繁衍极慢，农林与魔导劳效卓绝，唯重工与火器薄弱。",
    "strengths": [
      "农林、草药与魔导岗位劳效 1.35，其余岗位 1.15",
      "寿命约 450 年，单兵战力 1.35，森林地形额外 +25%",
      "巡岭古木与月影秘术可构筑低损森林防线"
    ],
    "weaknesses": [
      "人口增长缓慢，经不起消耗战",
      "无出海口、轻重工业薄弱，开阔平原惧空艇炮火与重甲冲锋",
      "与凯里亚巨人有领土血仇，外交破冰成本极高"
    ],
    "defaultManor": "晨露庄园",
    "defaultLord": "瑟兰妮尔·月语",
    "defaultHeir": "艾拉瑞尔·月语",
    "specialUnitName": "巡岭古木",
    "specialUnitDesc": "由树精与古木共生唤醒的活体战争堡垒，根须缠足、枝干为盾，可在森林与丘陵中缓缓推进，承受炮火并碾碎步阵。"
  },
  "giant": {
    "id": "giant",
    "name": "巨人",
    "subtitle": "凯里亚冰原的泰坦后裔 · 少而强的重工霸主",
    "summary": "昔年凯里亚冰原的泰坦后裔，长冬血战与极北魔潮后，巨人王庭大部南迁南境高地，将冰原旧港让与人类商帮沿用凯里亚旧名，唯寒骨城旧炉犹存。巨人身高四米、寿逾两百载，矿林、工业与重锻劳效三倍于人，粮耗却高达 2.5 倍；人口稀少、补员昂贵，若能撑起黑铁军备，少量巨人战士便足以撕开常备步阵。",
    "strengths": [
      "矿、林、工业与重锻劳效 3.0，重工产能冠绝大陆",
      "单兵战力 4.0，免极寒损耗，少量战士即可破常备步阵",
      "矿业与工业组合物资额外 +30%，寒铁与巨人红酒利厚"
    ],
    "weaknesses": [
      "纯巨人容量仅 25%，增长 0.5%/季，征募补员成本三倍",
      "粮耗 2.5 倍且农商平庸，缺粮与远征补给压力大",
      "极端排外易招联合封锁，连败可能引发氏族夺权"
    ],
    "defaultManor": "霜锤庄园",
    "defaultLord": "卡萨尔·霜锤",
    "defaultHeir": "托尔格林·霜锤",
    "specialUnitName": "泰坦巨人战士",
    "specialUnitDesc": "身披寒铁重甲、手持攻城巨锤的巨人精锐，冲阵时如移动山岳；少量便可撕开步阵、徒手破城，却不耐久战与缺粮之苦。"
  },
  "undead": {
    "id": "undead",
    "name": "亡灵",
    "subtitle": "高地王国的生死共处者 · 免粮不死的死灵军团",
    "summary": "承继古高地诺瑟理王统的死灵诸侯：泰坦南迁争地后，诺瑟理亡灵贵族北徙中部地峡、合流诸死灵城邦结成死神联盟，仍保留生者集市与亡灵塔并立的旧制。普通亡灵不食五谷、劳效 0.7，战后可取阵亡者转化兵员；然而自然增长为零，须依托墓园与魂火补充人口，且畏惧成建制光耀净化。",
    "strengths": [
      "全员免粮，亡灵兵常规军费再减 40%",
      "免疫常规士气崩溃、中毒与疲劳，战后可转化阵亡者补充兵员",
      "高阶亡灵具神圣反抗，受光耀伤害时反噬来源双倍暗蚀"
    ],
    "weaknesses": [
      "自然增长为零，须靠转化墓园、魂石与战后收割补充人口",
      "普通亡灵劳效 0.7、战力 0.7，受光耀与净化伤害 +50%",
      "外交受文化偏见排斥，死灵主将阵亡则低阶亡灵战力腰斩"
    ],
    "defaultManor": "寂语庄园",
    "defaultLord": "莫德雷德·艾格斯",
    "defaultHeir": "奈瑟斯·灰烬",
    "specialUnitName": "苍白之手",
    "specialUnitDesc": "高地王国的王牌死灵军团，白骨骑士与高阶亡灵结阵而行，免疫常规士气崩溃；只要主将尚在，便能在箭雨与炮火中持续推进。"
  }
}

const _BASE_RESOURCE_LORE: Dictionary = {
  "gold": {
    "name": "金币",
    "short": "金",
    "shortName": "金",
    "unit": "枚",
    "category": "currency",
    "desc": "黑铁时代的硬通货，用于建设、征募、雇佣、市场采购与维持军饷。"
  },
  "food": {
    "name": "粮食",
    "short": "粮",
    "shortName": "粮",
    "unit": "石",
    "category": "basic",
    "desc": "领民与军团的口粮，春耕秋收各有增幅，严冬与缺粮将直接动摇治安与人口。"
  },
  "wood": {
    "name": "木材",
    "short": "木",
    "shortName": "木",
    "unit": "方",
    "category": "basic",
    "desc": "营造屋舍、工坊与城防的基础材料，密林与伐木建筑可稳定供给。"
  },
  "stone": {
    "name": "石料",
    "short": "石",
    "shortName": "石",
    "unit": "方",
    "category": "basic",
    "desc": "砌筑城墙、府邸与要塞的基石，采石场与山地矿脉出产最丰。"
  },
  "coal": {"name":"煤炭","short":"煤","shortName":"煤","unit":"吨","category":"basic","desc":"煤矿开采煤层，供应高炉与蒸汽动力站。"},
  "horses": {"name":"军马","short":"马","shortName":"马","unit":"匹","category":"basic","desc":"牧马场培育良驹，军事学院训练骑士。"},
  "steel": {"name":"钢材","short":"钢","shortName":"钢","unit":"锭","category":"industrial","desc":"高炉用煤炭和铁矿石炼出，机械工厂和重炮部队需要钢材。"},
  "parts": {"name":"机械零件","short":"零件","shortName":"零件","unit":"套","category":"industrial","desc":"用于组装蒸汽动力站、重炮和魔导飞艇。"},
  "mithril": {"name":"魔金","short":"魔金","shortName":"魔金","unit":"锭","category":"special","desc":"魔金冶炼厂从稀有矿脉中提取。"},
  "cores": {"name":"魔导核心","short":"核心","shortName":"核心","unit":"枚","category":"special","desc":"符文工坊用魔金和魔材刻成，可驱动魔像和魔导飞艇。"},
  "ironOre": {
    "name": "铁矿石",
    "short": "矿",
    "shortName": "矿",
    "unit": "筐",
    "category": "basic",
    "desc": "铁矿场与矿场开采的原矿，须送入冶炼厂配以木炭方能炼成金属；矿脉露头处常有黑铁时代遗下的废矿道。"
  },
  "metal": {
    "name": "金属",
    "short": "铁",
    "shortName": "铁",
    "unit": "锭",
    "category": "industrial",
    "desc": "冶炼厂以铁矿石与木炭炼出的铁、铜与寒铁，是锻造厂生产武器与重甲的根本；黑铁矿脉常与魔晶伴生于同一断层，深处偶见不锈的古加兰镇钉。"
  },
  "manaCrystal": {
    "name": "魔晶原石",
    "short": "晶",
    "shortName": "晶",
    "unit": "块",
    "category": "special",
    "desc": "魔晶矿与遗迹出土的未提纯晶簇，魔能躁动难以直接驱使，须经魔能精炼坊以草药中和后才成魔材。"
  },
  "magicMaterials": {
    "name": "魔法材料",
    "short": "魔材",
    "shortName": "魔材",
    "unit": "份",
    "category": "special",
    "desc": "魔能精炼坊提纯魔晶原石所得的精纯魔能结晶，用于法师塔、魔法兵军团与炼金室；自黑铁大采以来，北陆深层的魔晶脉正逐年退缩。"
  },
  "herbs": {
    "name": "草药",
    "short": "药",
    "shortName": "药",
    "unit": "捆",
    "category": "special",
    "desc": "密林与草药田采集的药草，炼金室借此提产药剂并调养伤者；晨露城配制的苦艾汤剂亦能稍缓南陆红雾蚀症。"
  },
  "tools": {
    "name": "工具",
    "short": "具",
    "shortName": "具",
    "unit": "套",
    "category": "industrial",
    "desc": "工坊打磨的工匠器具，可提升矿林采集与营建效率，亦是开辟新区的必备。"
  },
  "weapons": {
    "name": "武器",
    "short": "兵",
    "shortName": "兵",
    "unit": "批",
    "category": "industrial",
    "desc": "锻造厂出产的枪械、弩机与寒铁兵器，用于征募、换装与军团出征；近年列装的抑魔弹头，实以圣加兰镇纹残渣淬炼而成。"
  },
  "relics": {
    "name": "古代遗物",
    "short": "遗",
    "shortName": "遗",
    "unit": "件",
    "category": "special",
    "desc": "古艾格斯与圣加兰十二契约戒时代遗留的奇物，可换取列强敬意、镇压邪祟或稳固帝国霸权；隐秘贤者与夜之国皆在暗中搜求。"
  }
}

const _BASE_SEASON_LABELS: Dictionary = {
  "spring": "春",
  "summer": "夏",
  "autumn": "秋",
  "winter": "冬"
}

const _BASE_MONTH_LABELS: Dictionary = {
	1: "一月·凛冬",
	2: "二月·残冬",
	3: "三月·初春",
	4: "四月·仲春",
	5: "五月·暮春",
	6: "六月·初夏",
	7: "七月·盛夏",
	8: "八月·季夏",
	9: "九月·金秋",
	10: "十月·深秋",
	11: "十一月·初冬",
	12: "十二月·严冬"
}

const _BASE_STAGE_LORE: Dictionary = {
  "manor_lord": {
    "title": "庄园领主",
    "badge": "I",
    "desc": "守着一处庄园与一座附庸村庄，在列强夹缝间开垦荒地、收拢流民、探索近郊资源点，迈出黑铁时代的第一步。",
    "unlocks": [
      "庄园与村庄基础区块建设",
      "农田、伐木场、采石场与铁矿等基础资源点经营",
      "酒馆招募与小型私人武装编制",
      "周边无主资源点的探索与占领"
    ]
  },
  "regional_lord": {
    "title": "地方领主",
    "badge": "II",
    "desc": "辖下已有多个村庄、矿场与贸易点，拥有独立军团与地方行政，开始在地方诸侯与王国官吏之间周旋博弈。",
    "unlocks": [
      "议事厅与地方行政机构",
      "炼金室、法师塔等进阶建筑",
      "多军团编制与军团将领委任",
      "与地方诸侯、商会的通商与外交"
    ]
  },
  "duke": {
    "title": "大公 / 公爵",
    "badge": "III",
    "desc": "坐拥多座城镇与要塞，建立完整行政体系，可与国家级势力分庭抗礼，并以联姻、会盟与兵威号令一方诸侯。",
    "unlocks": [
      "王宫建设前置与公爵级行政体系",
      "多城镇、要塞与资源点的统筹治理",
      "高级兵种、重装军团与大型会战",
      "与列强及诸侯的会盟、联姻与博弈"
    ]
  },
  "king": {
    "title": "国王",
    "badge": "IV",
    "desc": "正式建立独立王国，定都称制，拥有国家军队与完整外交权；当疆土与炉火越过某道界线，云端之城与地底旧约皆会投来目光。",
    "unlocks": [
      "王宫与王国级行政体系",
      "独立国家军队与完整外交宣战权",
      "王国级盟友、条约与诸侯册封",
      "建立帝国的资格与前置条件"
    ]
  },
  "emperor": {
    "title": "皇帝",
    "badge": "V",
    "desc": "超越王国的真正统治结构：以枢密院总揽国政，以总督治理广土，以臣属国纳贡输血，以帝国军团与帝国法令推进世界霸权；只是当炉火燃遍双陆，云端之上与裂谷之下的旧主未必再甘于旁观。",
    "unlocks": [
      "帝国枢密院等帝国级行政机构",
      "总督委任与地方自治",
      "臣属国管理与纳贡博弈",
      "帝国级军团编制与五项帝国法令",
      "世界霸权外交与统一进度"
    ]
  }
}

const _BASE_BUILDING_CATEGORY_LABELS: Dictionary = {
  "economy": "经济",
  "industry": "工业",
  "civic": "民生",
  "military": "军事",
  "politics": "政治"
}

const _BASE_CONTINENT_LABELS: Dictionary = {
  "north_continent": "北大陆",
  "central_isthmus": "中部地峡",
  "south_continent": "南大陆",
  "islands": "安纳拉群岛",
  "ocean": "五海"
}

const _BASE_TERRAIN_LABELS: Dictionary = {
  "ocean": "海洋",
  "plains": "平原",
  "farmland": "农田",
  "forest": "森林",
  "hills": "丘陵",
  "basin": "盆地",
  "mountain": "山脉",
  "tundra": "冻原",
  "swamp": "沼泽",
  "desert": "荒漠",
  "urban": "城镇"
}

const TERRAIN_SUMMARY: Dictionary = {
  "ocean": "五海深水航道，舰队、民船和纯空军可通行。海况随季节波动。",
  "plains": "开阔平原：行军畅通（移耗 1），骑兵冲锋与追击效率最高。",
  "farmland": "肥沃农田：行军畅通（移耗 1），粮食产出 +15%、月人口增长 +2，骑兵占优。",
  "forest": "林海密布：行军较慢（移耗 2），守军防御 +10%，轻步兵与弓弩兵占优，可隐蔽行迹。",
  "hills": "起伏丘陵：行军较慢（移耗 2），守军防御 +15%，弓弩与枪兵依托高地压制骑兵。",
  "basin": "环山盆地：行军较慢（移耗 2），守军防御 +15%，粮食 +8%、月人口增长 +1，易守难攻。",
  "mountain": "险峻山地：行军极艰（移耗 3），守军防御 +40%，重装与骑兵受阻，可隐蔽行迹。",
  "tundra": "极北冻原：行军较慢（移耗 2），守军防御 +5%，重步与枪兵稳健，巨人耐寒占优。",
  "swamp": "泥泞沼泽：行军较慢（移耗 2），守军防御 +10%，法师与轻步占优，骑兵重装深陷。",
  "desert": "砾石荒漠：行军较慢（移耗 2），骑兵与重装略受迟滞，远征宜备足粮秣。",
  "urban": "繁华城镇：街道畅通（移耗 1），守军防御 +25%，金币 +8/月、人口上限 +40，巷战克骑兵。"
}

const _BASE_NODE_LORE: Dictionary = {
  "none": {
    "name": "无主荒野",
    "flavor": "未经勘明的荒野与海疆，无天然资源产出且不可开辟领地区块，却是行军纵深与战略缓冲的必经之地。"
  },
  "manor_seat": {
    "name": "庄园核心",
    "flavor": "石墙与尖顶围起的领主府邸，炉火、粮仓与旗帜在此扎根，是一方基业的起点。"
  },
  "village": {
    "name": "村庄",
    "flavor": "炊烟与鸡鸣聚成的村落，耕田纳粮、生育人口，是领地最朴素的根脉。"
  },
  "farmland": {
    "name": "良田",
    "flavor": "黑土肥沃、沟渠纵横的成片田地，春种秋收，一季丰年可养活一整个庄园。"
  },
  "forest_grove": {
    "name": "密林",
    "flavor": "古木参天的密林深处，既有上好的栋梁之材，也藏着草药、猎场与林间精怪的低语。"
  },
  "iron_mine": {
    "name": "铁矿场",
    "flavor": "裸露在外的暗红矿脉，炉火一燃便化为寒铁与刀剑；老矿工偶会在深巷岩壁摸到刻着古加兰数字的界碑。"
  },
  "stone_quarry": {
    "name": "采石场",
    "flavor": "层理分明的灰白岩壁，凿出的条石将垒成城墙、要塞与王宫的基座。"
  },
  "gold_mine": {
    "name": "金矿场",
    "flavor": "溪床与岩缝间闪烁的砂金，直接铸成金币流入金库，也最容易引来贪婪的目光。"
  },
  "silver_mine": {
    "name": "银矿场",
    "flavor": "银脉与铅铁伴生，既出白银通货，也供少量金属；矿道幽深，常藏意外之喜与隐患。"
  },
  "mana_crystal": {
    "name": "魔晶矿",
    "flavor": "冷却的岩层里生长着湛蓝魔晶，是法师塔、炼金室与魔法兵军团的命脉所在；地脉震动时，晶簇会发出如钟鸣般的细碎回声。"
  },
  "spice_estate": {
    "name": "香料庄园",
    "flavor": "海风与暖阳滋养的香料种植园，豆蔻、胡椒与香脂由此装船，换回成箱的金币；南风太盛的年份，船员总说香料里混着裂谷的铁锈味。"
  },
  "ancient_ruin": {
    "name": "古代遗迹",
    "flavor": "被藤蔓与流沙掩埋的圣加兰或古艾格斯遗迹，符文石门后沉睡着遗物、秘法与不欢迎访客的守卫；门楣的断纹与今日黑铁炉膛的镇纹竟有几分神似。"
  },
  "fortress": {
    "name": "军事要塞",
    "flavor": "扼守要道的石砌堡垒，箭楼与炮位俯瞰四野，是驻军、屯粮与威慑边境的钉子；地峡一带的旧垒基石上，还留着圣加兰时期的界标。"
  },
  "port": {
    "name": "港口",
    "flavor": "桅杆林立的港湾，南北商船在此装卸香料与魔晶原石；五海礁石下沉着圣加兰最后的测绘船，而水手从不多问打捞上来的封铅木箱。"
  },
  "city": {
    "name": "大型城镇 / 王都",
    "flavor": "街巷纵横、钟楼高耸的城镇，百业辐辏、人烟阜盛；王都的地下排水道与旧城墙根，往往比地面上的王朝更早建成。"
  }
}

const _BASE_UNIT_LORE: Dictionary = {
  "light_infantry": {"name": "征召民兵", "role": "填线", "desc": "农闲时操练、战时上阵的民兵，便宜易补，是早期各国军队的主体。学会排枪齐射后可换装为排枪步兵。"},
  "heavy_infantry": {"name": "重步兵", "role": "早期中坚", "desc": "披挂重甲、持大盾的正面步卒，结阵推进时压制民兵与弓弩兵，但行动迟缓。"},
  "spearman": {"name": "枪兵", "role": "反骑兵", "desc": "长枪如林、专破骑阵的防御兵种，据守隘口时可令骑兵折戟，却惧远程齐射。"},
  "volley_infantry": {"name": "排枪步兵", "role": "主力扛线", "desc": "三列轮放的火枪步兵，承受伤亡、稳住组织度，掩护火炮输出。惧怕炮火。"},
  "jager": {"name": "猎兵", "role": "山林散兵", "desc": "散开作战的神射手，专打弓弩兵与炮手，在林地和山地最为致命，怕重骑冲锋。"},
  "trench_grenadier": {"name": "堑壕掷弹兵", "role": "坚守", "desc": "掘壕据守的精锐步兵，投弹击退任何骑兵，只有重炮与魔法能把他们赶出战壕。"},
  "heavy_armor": {"name": "重装兵", "role": "正面突破", "desc": "厚甲重械、耗资甚巨的破阵主力，正面冲垮步骑防线；内衬嵌有抑魔黑铁片以抗咒法，久披者却常称耳畔有铁砧低语。"},
  "cavalry": {"name": "骠骑兵", "role": "侦察追击", "desc": "轻装快马，擅长侦察、追歼溃兵，突袭弓弩兵、法师和炮位，对枪阵与坚城束手。占军团三成时可提前探明迷雾。"},
  "dragoon": {"name": "龙骑兵", "role": "骑马火枪", "desc": "骑马行军、下马射击的火枪兵，并非骑龙的人。不怕枪阵，能压制骠骑兵。"},
  "knight": {"name": "胸甲骑兵", "role": "正面冲阵", "desc": "胸甲护身的重骑兵，冲垮弓弩兵、民兵与猎兵，撞上枪阵则损失惨重。"},
  "lancer": {"name": "枪骑兵", "role": "后期突击", "desc": "持长矛的精锐骑兵，专打其他骑兵，追击能力与骠骑兵相当。"},
  "archer": {"name": "弓弩兵", "role": "远程输出", "desc": "以强弩与长弓倾泻箭雨，对无盾步兵效果显著；近身脆弱，需要步阵与城防遮蔽。"},
  "mage": {"name": "魔法兵", "role": "对付重甲", "desc": "掌控防护、咒法与塑能的远程魔法军团，可压制重装并辅助友军；黑铁时代每每举杖，都须先在法师塔下校准被炉火扰乱的位面杂音。"},
  "field_gun": {"name": "野战炮", "role": "早期火力", "desc": "青铜铸成的前装炮，轰击密集步阵。每门炮配两名步兵掩护才能发挥全部战力。"},
  "horse_gun": {"name": "驮载骑炮", "role": "机动火力", "desc": "减重炮架配快马牵引，能跟上机动部队，但自身几乎没有防护。"},
  "canister_gun": {"name": "霰雨炮", "role": "杀伤步兵", "desc": "近距离泼洒弹丸，任何步兵横队都难以承受；对工事无能为力。"},
  "artillery": {"name": "破城重炮", "role": "攻坚", "desc": "以延时弹轰开城墙，削弱守方工事，也能击穿重装兵。转移阵地缓慢，须防骑兵突袭。"},
  "special": {"name": "种族近卫", "role": "种族精锐", "desc": "各族独有的王牌兵种，数量有限却足以左右战局；其编制与战吼仍保留着圣加兰旧约前的古制。"},
  "griffin_rider": {"name": "狮鹫骑兵", "role": "空中突击", "desc": "须在魔兽苑完成魔能驯化后方可征募、耗费魔材可观的高空奇袭兵种，四族各驯化专属坐骑，数值与克制各异：纯空编队可无视山脉与海洋障碍直飞越境，战斗中免疫所有地形战力惩罚，但畏惧弓弩齐射与魔法对空。"},
  "golem": {"name": "符文魔像", "role": "防守", "desc": "魔导核心驱动的石像，依赖魔材补给，防御高但移动缓慢。"},
  "steam_airship": {"name": "黑铁蒸汽飞艇", "role": "空中炮舰", "desc": "弗利茨工坊与黑铁高炉催生的重型蒸汽浮空炮舰：高空轰炸可削减守军城防与地形掩体（最多 35%），重创重装方阵，但机动偏慢且怕空骑缠斗。"},
  "arcane_airship": {"name": "魔导飞艇", "role": "空中炮舰", "desc": "空中炮台，补充损失需要钢材、机械零件和魔导核心。"}
}

# 四族专属空军（狮鹫槽位）的定位与特性说明；名称与数值见 GameConstants.RACE_UNIT_VARIANTS
const RACE_AIR_UNIT_LORE: Dictionary = {
  "human": {"role": "制空空骑", "trait": "空中缠斗：甲胄更厚，专门克制敌方空骑与飞艇"},
  "elf": {"role": "掠射游骑", "trait": "鞍上掠射：攻击享受精灵弓术加成，猎杀法师与轻步兵"},
  "giant": {"role": "破阵重爪", "trait": "俯冲破阵：攻防最高、口粮消耗大，专撕重步兵与枪阵"},
  "undead": {"role": "夜袭蝠群", "trait": "廉价蝠群：征募与军饷最省，适合成群袭扰骑兵与步兵"}
}

const _BASE_RELATION_LABELS: Dictionary = {
  "hostile": "敌对",
  "tense": "紧张",
  "neutral": "中立",
  "friendly": "友善",
  "allied": "盟友",
  "vassal": "臣属"
}

const _BASE_FACTION_LORE: Dictionary = {
  "green": "以续亚秩序之塔建在圣加兰旧祭坛之上，宣称承继第四纪元正统，却对塔底封存的十二戒残卷讳莫如深。",
  "kyria": "巨人王庭南迁后由人类商帮接管的冰原旧港，沿用凯里亚旧名立国，仍以寒铁、毛皮与泰坦酿酒法连通南北商路。",
  "sylvan": "白银灰约唯一仍留存地面的缔约族裔，长老院借月坠湖水镜监视着北陆炉火与魔能潮汐的消长。",
  "fritz": "推翻旧帝党而起的工坊强藩，蒸汽飞艇与栓动步枪的摇篮，暗巷里却仍流通着帝党旧勋的半枚裂戒。",
  "death": "诺瑟理亡灵贵族北徙中部地峡后合流而成的死灵诸邦，扼守南北咽喉，生者集市与亡灵塔同在一道关墙之下。",
  "highland": "自极北冰原长途南迁的泰坦巨人新王庭，借南陆丰沛矿脉重燃重锻炉火，背倚猩红裂谷而面北自守。",
  "night": "隐于南陆暮霭与古墓之间的血裔王国，与古艾格斯旧族及魔女血脉瓜葛极深，对圣加兰遗物向来志在必得。",
  "isles": "以百舌港与赫利阿城为枢纽的地精与海商同盟，五海礁石下沉着圣加兰最后的测绘船，而他们最擅打捞禁货。",
  "iron_crown": "盘踞北陆东境的铁血军工帝国，以黑铁重甲、常备边防军团与高炉军械威压诸邦，向来视周边小邦为囊中之物。",
  "aurelia": "雄踞南陆东南的古老黄金帝国，凭良港海贸、繁盛城邦与纵横外交维系南境秩序，与夜之国及泰坦王庭鼎足而立。",
  "frost_clan": "游牧于极北冻原边缘的泰坦分支部族，以巨兽角骨与寒铁重斧闻名，虽少建城邦却极擅山地雪原突袭。",
  "sand_league": "横跨南陆沙海与盐路的哥布林及商帮松散同盟，凭驼队与暗市流通魔晶原石、香料与稀有矿石，唯利是从。"
}

const _BASE_BUILDING_LORE: Dictionary = {
  "farm": "黑土肥沃的庄园田垄，唯有春雪融尽时才会露出旧纪元埋下的石砌界桩。",
  "lumber_camp": "林间斧声终日不绝，老伐木工仍避开树皮上刻有精灵月纹的古木。",
  "quarry": "条石层层剥落，有时会切出带着圣加兰灰浆痕迹的古代地基。",
  "iron_mine": "黑铁矿越往深处越带寒意，矿灯照见的不锈镇钉至今无人敢拔。",
  "smelter": "高炉里木炭与碎矿层层相叠，炉工凭火色判断铁水成色，废渣堆成的小山是领地繁荣的另一种刻度。",
  "forge": "鼓风炉日夜吞吐暗红铁汁，抑魔弹头与枪管便在此取代了旧日的法杖。",
  "workshop": "铜齿轮与锅炉图纸在案头堆叠，地精与人类匠师争论着蒸汽压力的极限。",
  "alchemy_lab": "银绿药釜遮掩着苦艾与铁锈的气息，配方半数出自晨露城与隐秘贤者的残抄。",
  "housing": "炊烟与瓦檐延展着领地的生机，流民们很少追问这座庄园从前属于哪位旧主。",
  "tavern": "麦酒泡沫下流动着七种族的暗语：裂戒、船票、旧贵族名帖与悬赏都在此易手。",
  "market": "金秤两端称量着香料、魔晶原石与银锭，偶尔也会悄悄称量不记入官账的遗物。",
  "institute": "长廊尽头的灯彻夜不熄，争论声盖过了钟楼，墙上钉满了被推翻的旧结论。",
  "trade_port": "石砌防波堤与起重木吊矗立在五海浪涛之间。军团在此登上同港舰队，殖民队则可花五枚金币租一艘民船。",
  "shipyard": "船匠在港内的干船坞铺好龙骨，逐艘建造和修理军舰。扩建船坞后，弩炮战舰与重型战舰也能在此下水。",
  "naval_academy": "铸铁潮汐仪旁摆满彩色船模。学员练习齐射、接舷和护卫，再到本港的船坞旁学习火攻与舰队编组。每级学院增加一名海军将领的培养名额。",
  "coastal_battery": "炮手把射界刻在石栏上。每月第一支闯入射界或留在岸外的敌舰队会遭到炮击，运兵船沉没时船上的士兵全部阵亡。",
  "lighthouse": "守塔人彻夜添油。领航员循灯辨认浅滩，己方舰队穿过浓雾时仍能保持航速。",
  "stock_exchange": "老实赚钱，很枯燥吧。——黑铁交易所大厅铜牌铭文；红木报价板随战报、商船与禁令翻动，多少领主与商贾在一纸涨跌间倾家荡产，又在一夜之间富可敌国。",
  "barracks": "从长枪方阵到黑铁线列，操练号子仍沿用所罗门旧帝国传下的鼓点。",
  "archery_range": "箭簇扎进稻草，靶场的号令声从清晨响到日落。",
  "stable": "骑哨守护着官道两翼，老马总在靠近古代遗迹时不安地打着响鼻。",
  "city_wall": "灰石城墙上嵌着铁箍与炮位，墙基里按古俗埋入一枚无字铅牌以镇地脉。",
  "arcane_spire": "高塔尖端悬着校准仪，在黑铁炉火掀起的位面杂音里替施法者守住一丝清明。",
  "mana_refinery": "精炼师把魔晶原石浸入草药汤剂缓缓降温，躁动的魔能才肯凝成可用的魔材，稍有差池整间工坊便会结满紫霜。",
  "griffin_aerie": "驯兽师以魔晶粉喂养幼年狮鹫，铁笼外的符文圈日夜嗡鸣，唯有研究透魔能共鸣的领地才敢让它们振翅出巢。",
  "manor_hall": "领主印戒压在羊皮税册之上，壁炉后那道窄门通往历代主人留下的密档匣。",
  "council_hall": "长桌与蜡印开始把零散村落编织成邦国，诸侯的试探与密约也随之落座。",
  "royal_palace": "钟楼九响宣示新王加冕，地窖最深处照例为未来可能降临的云端使节留了一席。",
  "imperial_senate": "帝国枢密院的铜穹顶下，五大法令的蜡印足以让双陆诸邦同时屏息。"
}

const _BASE_DECREE_LORE: Dictionary = {
  "pax_cultivation": "效法圣加兰盛世初期的休养生息之约，让流民与耕犁先于刀剑扎根疆土。",
  "iron_mobilization": "以全境炉火与矿脉强催军备，代价是北陆地脉的魔晶潮汐加速沉降。",
  "mercantile_charter": "承袭百舌港七族互市旧章，让金币与商船替帝国先一步敲开列强关口。",
  "arcane_inquisition": "沿用圣加兰黄昏前夜的禁魔清查旧档——当年那道诏令未能阻止黄昏，却留下了最严酷的镇纹。",
  "vassal_levy": "以宗主之名重征属国岁贡与兵役，历代短命霸权往往皆折戟于这道令箭之后。"
}

static var RACE_LORE: Dictionary = _BASE_RACE_LORE.duplicate(true)
static var RESOURCE_LORE: Dictionary = _BASE_RESOURCE_LORE.duplicate(true)
static var SEASON_LABELS: Dictionary = _BASE_SEASON_LABELS.duplicate(true)
static var MONTH_LABELS: Dictionary = _BASE_MONTH_LABELS.duplicate(true)
static var STAGE_LORE: Dictionary = _BASE_STAGE_LORE.duplicate(true)
static var BUILDING_CATEGORY_LABELS: Dictionary = _BASE_BUILDING_CATEGORY_LABELS.duplicate(true)
static var CONTINENT_LABELS: Dictionary = _BASE_CONTINENT_LABELS.duplicate(true)
static var TERRAIN_LABELS: Dictionary = _BASE_TERRAIN_LABELS.duplicate(true)
static var NODE_LORE: Dictionary = _BASE_NODE_LORE.duplicate(true)
# 兵种显示名：Mod 改过的文案优先，其次按种族取名；种族不明时用通用名
static func unit_name(unit_type: String, race: String = "") -> String:
	var written := str((UNIT_LORE.get(unit_type, {}) as Dictionary).get("name", ""))
	if not written.is_empty() and written != str((_BASE_UNIT_LORE.get(unit_type, {}) as Dictionary).get("name", "")): return written
	if unit_type == "special" and RACE_LORE.has(race): return str(RACE_LORE[race].get("specialUnitName", "种族近卫"))
	return str(GameConstants.unit_def(unit_type, race).get("name", unit_type))

static var UNIT_LORE: Dictionary = _BASE_UNIT_LORE.duplicate(true)
static var RELATION_LABELS: Dictionary = _BASE_RELATION_LABELS.duplicate(true)
static var FACTION_LORE: Dictionary = _BASE_FACTION_LORE.duplicate(true)
static var BUILDING_LORE: Dictionary = _BASE_BUILDING_LORE.duplicate(true)
static var DECREE_LORE: Dictionary = _BASE_DECREE_LORE.duplicate(true)


static func reset_lore_overrides() -> void:
	RACE_LORE = _BASE_RACE_LORE.duplicate(true)
	RESOURCE_LORE = _BASE_RESOURCE_LORE.duplicate(true)
	SEASON_LABELS = _BASE_SEASON_LABELS.duplicate(true)
	MONTH_LABELS = _BASE_MONTH_LABELS.duplicate(true)
	STAGE_LORE = _BASE_STAGE_LORE.duplicate(true)
	BUILDING_CATEGORY_LABELS = _BASE_BUILDING_CATEGORY_LABELS.duplicate(true)
	CONTINENT_LABELS = _BASE_CONTINENT_LABELS.duplicate(true)
	TERRAIN_LABELS = _BASE_TERRAIN_LABELS.duplicate(true)
	NODE_LORE = _BASE_NODE_LORE.duplicate(true)
	UNIT_LORE = _BASE_UNIT_LORE.duplicate(true)
	RELATION_LABELS = _BASE_RELATION_LABELS.duplicate(true)
	FACTION_LORE = _BASE_FACTION_LORE.duplicate(true)
	BUILDING_LORE = _BASE_BUILDING_LORE.duplicate(true)
	DECREE_LORE = _BASE_DECREE_LORE.duplicate(true)


static func _merge_lore_dict(
	target: Dictionary,
	incoming: Dictionary,
	path: String,
	warnings: Array,
	int_keys: bool = false
) -> bool:
	var changed := false
	for raw_k in incoming.keys():
		var val: Variant = incoming[raw_k]
		var target_key: Variant = raw_k
		if int_keys:
			var k_txt := str(raw_k).strip_edges()
			if not k_txt.is_valid_int():
				warnings.append("lore.%s 键 %s 必须是 1~12 的月份整数，已跳过" % [path, str(raw_k)])
				continue
			target_key = int(k_txt)
		else:
			target_key = str(raw_k)

		if not target.has(target_key):
			warnings.append("lore.%s 含未知字段 %s，已跳过" % [path, str(target_key)])
			continue

		var cur: Variant = target[target_key]
		var cur_t := typeof(cur)
		var val_t := typeof(val)
		if cur_t == TYPE_DICTIONARY:
			if val_t != TYPE_DICTIONARY:
				warnings.append("lore.%s.%s 必须是对象，已跳过" % [path, str(target_key)])
				continue
			if _merge_lore_dict(cur as Dictionary, val as Dictionary, "%s.%s" % [path, str(target_key)], warnings, false):
				changed = true
		elif cur_t == TYPE_ARRAY:
			if val_t != TYPE_ARRAY:
				warnings.append("lore.%s.%s 必须是数组，已跳过" % [path, str(target_key)])
				continue
			var str_arr: Array = []
			for item in (val as Array):
				str_arr.append(str(item))
			target[target_key] = str_arr
			changed = true
		elif cur_t == val_t:
			target[target_key] = val
			changed = true
		else:
			warnings.append("lore.%s.%s 类型不匹配，已跳过" % [path, str(target_key)])
	return changed


static func apply_lore_overrides(lore: Dictionary) -> Dictionary:
	reset_lore_overrides()
	if lore.is_empty():
		return { "appliedKeys": [], "warnings": [] }

	var key_map: Dictionary = {
		"raceLore": RACE_LORE, "RACE_LORE": RACE_LORE,
		"resourceLore": RESOURCE_LORE, "RESOURCE_LORE": RESOURCE_LORE,
		"seasonLabels": SEASON_LABELS, "SEASON_LABELS": SEASON_LABELS,
		"monthLabels": MONTH_LABELS, "MONTH_LABELS": MONTH_LABELS,
		"stageLore": STAGE_LORE, "STAGE_LORE": STAGE_LORE,
		"buildingCategoryLabels": BUILDING_CATEGORY_LABELS, "BUILDING_CATEGORY_LABELS": BUILDING_CATEGORY_LABELS,
		"continentLabels": CONTINENT_LABELS, "CONTINENT_LABELS": CONTINENT_LABELS,
		"terrainLabels": TERRAIN_LABELS, "TERRAIN_LABELS": TERRAIN_LABELS,
		"nodeLore": NODE_LORE, "NODE_LORE": NODE_LORE,
		"unitLore": UNIT_LORE, "UNIT_LORE": UNIT_LORE,
		"relationLabels": RELATION_LABELS, "RELATION_LABELS": RELATION_LABELS,
		"factionLore": FACTION_LORE, "FACTION_LORE": FACTION_LORE,
		"buildingLore": BUILDING_LORE, "BUILDING_LORE": BUILDING_LORE,
		"decreeLore": DECREE_LORE, "DECREE_LORE": DECREE_LORE,
	}
	var applied_keys: Array = []
	var warnings: Array = []
	for raw_k in lore.keys():
		var k_str := str(raw_k)
		if not key_map.has(k_str):
			warnings.append("lore.%s 为不支持的覆盖键，已跳过" % k_str)
			continue
		var incoming_v: Variant = lore[raw_k]
		if typeof(incoming_v) != TYPE_DICTIONARY:
			warnings.append("lore.%s 必须是 JSON 对象，已跳过" % k_str)
			continue
		var target_dict: Dictionary = key_map[k_str]
		var is_months := (k_str == "monthLabels" or k_str == "MONTH_LABELS")
		if _merge_lore_dict(target_dict, incoming_v as Dictionary, k_str, warnings, is_months):
			if not applied_keys.has(k_str):
				applied_keys.append(k_str)
	return { "appliedKeys": applied_keys, "warnings": warnings }
