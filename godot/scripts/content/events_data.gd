class_name EventsData
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 酒馆人物池与月度事件库
# 由 0.2.x 版本 1:1 移植（Godot 4.7.2-stable 标准版 GDScript）
# - TAVERN_CHARACTER_POOL：15 位可招募人物（三维 1~10 档）
# - EVENT_LIBRARY：30 个月度大战略事件（花费一律走 cost 字段）
# - pick_month_event：纯确定性 roll_fn 驱动，零随机源
# ============================================================================

const STAGE_ORDER: Dictionary = {
	"manor_lord": 0,
	"regional_lord": 1,
	"duke": 2,
	"king": 3,
	"emperor": 4,
}

const TAVERN_CHARACTER_POOL: Array = [
  {
    "id": "tavern_steward_aldwyn",
    "name": "阿尔德温·灰笔",
    "title": "落魄账房",
    "race": "human",
    "role": "steward",
    "command": 2,
    "stewardship": 8,
    "diplomacy": 5,
    "upkeepGold": 6,
    "hireCostGold": 70,
    "injuredMonthsLeft": 0,
    "bio": "曾在以续亚钟楼区替商行理账二十年，因不肯替权贵做假账而流落边地。一支秃笔、半册旧账簿，便能将庄园钱粮理得井井有条。",
    "trait": "精打细算：内政调度沉稳，账目少有冗余开支"
  },
  {
    "id": "tavern_steward_lissel",
    "name": "莉瑟尔·晨露",
    "title": "林间执事",
    "race": "elf",
    "role": "steward",
    "command": 2,
    "stewardship": 9,
    "diplomacy": 6,
    "upkeepGold": 8,
    "hireCostGold": 95,
    "injuredMonthsLeft": 0,
    "bio": "出身晨露城草药世家，因厌倦长老院无休止的争论而离林游历。她熟悉加兰语公文与林木账册，温声细语间便把一季农桑安排停当。",
    "trait": "长青之才：政务与资源调度细密，历数十年而不倦"
  },
  {
    "id": "tavern_steward_elena",
    "name": "伊莲娜·灰袍",
    "title": "隐秘贤者大档案师",
    "race": "elf",
    "role": "steward",
    "command": 3,
    "stewardship": 8,
    "diplomacy": 9,
    "upkeepGold": 12,
    "hireCostGold": 140,
    "injuredMonthsLeft": 0,
    "bio": "半精灵血统的隐秘贤者学者，专精古加兰语与位面记录。她带着一箱誊抄古卷与古加兰矿层、魔晶断层的拓片而来，既为领地整理典籍，也在暗中观察这位领主是否值得托付知识。",
    "trait": "博闻强识：遗物研究收益见涨，外交情报与典籍整理俱佳"
  },
  {
    "id": "tavern_steward_margaret",
    "name": "玛蒂尔达·铁蔷薇",
    "title": "摄政女总督",
    "race": "human",
    "role": "steward",
    "command": 4,
    "stewardship": 10,
    "diplomacy": 9,
    "upkeepGold": 15,
    "hireCostGold": 175,
    "injuredMonthsLeft": 0,
    "bio": "圣格里恩西南荒郡的前摄政官，三十岁便独力撑起三城赋税与赈济。她熟悉帝国式行省账法，也懂得如何在诸侯之间留足体面。",
    "trait": "总督之才：辖区产出与臣属忠诚俱稳，最擅理顺广土政务"
  },
  {
    "id": "tavern_general_walter",
    "name": "瓦尔特·所罗门",
    "title": "所罗门流亡军尉",
    "race": "human",
    "role": "general",
    "command": 9,
    "stewardship": 6,
    "diplomacy": 6,
    "upkeepGold": 13,
    "hireCostGold": 145,
    "injuredMonthsLeft": 0,
    "bio": "所罗门末裔，其族先祖曾执掌圣加兰十二契约戒中的军阵裂戒。因拒绝铁血十字会的邪祭而遭追猎，他隐姓埋名出没于塔诺与玛格萨酒馆，志在以军功重振家声。",
    "trait": "家传兵法：统兵严整，攻坚与步兵操练极有章法"
  },
  {
    "id": "tavern_general_grigor",
    "name": "格里高利·铁疤",
    "title": "玛格萨老兵",
    "race": "human",
    "role": "general",
    "command": 8,
    "stewardship": 4,
    "diplomacy": 4,
    "upkeepGold": 7,
    "hireCostGold": 78,
    "injuredMonthsLeft": 0,
    "bio": "在玛格萨黑市与魔兽潮里摸爬滚打三十年的老佣兵，左脸一道旧疤从眉骨拉到下颌。他知道哪条林道藏着盗匪，也知道如何让新兵在头一仗活下来。",
    "trait": "黑市宿将：熟悉盗匪与魔兽战法，佣兵中人脉极广"
  },
  {
    "id": "tavern_general_sebastian",
    "name": "塞巴斯蒂安",
    "title": "黄昏修道院苦修骑士长",
    "race": "human",
    "role": "general",
    "command": 9,
    "stewardship": 5,
    "diplomacy": 5,
    "upkeepGold": 14,
    "hireCostGold": 150,
    "injuredMonthsLeft": 0,
    "bio": "身披素灰斗篷的黄昏修道院骑士长，自圣加兰黄昏后便谨守“尘世守墓人”的旧誓。他追剿邪教与污染多年，若发现领主与拜血教或魔女家族勾结，会当即反目离去。",
    "trait": "铁血净世：擅清剿邪教与净化污染，对邪祟绝不留情"
  },
  {
    "id": "tavern_general_orlando",
    "name": "奥兰多·所罗门",
    "title": "裂戒流亡贵族",
    "race": "human",
    "role": "general",
    "command": 10,
    "stewardship": 5,
    "diplomacy": 7,
    "upkeepGold": 16,
    "hireCostGold": 190,
    "injuredMonthsLeft": 0,
    "bio": "所罗门旧部后裔，带着半枚圣加兰十二契约戒的残片与一身旧帝国军阵学问辗转列国——传说另一半随帝党散落弗利茨。他既能指挥重装突破，也懂得在战前以旧族名望为大军借道。",
    "trait": "裂戒将星：三军统率冠绝一时，擅以少数精兵撬动大战局"
  },
  {
    "id": "tavern_engineer_grim",
    "name": "格里姆·齿轮扳手",
    "title": "地精大工程师",
    "race": "goblin",
    "role": "engineer",
    "command": 5,
    "stewardship": 8,
    "diplomacy": 5,
    "upkeepGold": 12,
    "hireCostGold": 140,
    "injuredMonthsLeft": 0,
    "bio": "原赫利阿城首席技师，因坚持把实验锅炉装进议会大厅而被礼貌地请出实验室。他嗅着机油味就能判断蒸汽管路哪里漏气，对工业区的维护账目更是锱铢必较。",
    "trait": "蒸汽狂热：工业区运营维护费大减，军工物资产出见涨"
  },
  {
    "id": "tavern_engineer_borin",
    "name": "博林·黑砧",
    "title": "寒铁重锻师",
    "race": "giant",
    "role": "engineer",
    "command": 7,
    "stewardship": 7,
    "diplomacy": 2,
    "upkeepGold": 11,
    "hireCostGold": 110,
    "injuredMonthsLeft": 0,
    "bio": "巨人王庭南迁高地后，从寒骨城旧炉旁出走的巨人匠师，嫌冰霜议会的监工不懂淬火火候。他抡起锻造锤时像在敲打一座山，矿冶与要塞营造的手艺在南北大陆都排得上号。",
    "trait": "巨匠之手：擅长矿冶与要塞营造，锻炉前从不知疲倦"
  },
  {
    "id": "tavern_merchant_viktor",
    "name": "维克托·银秤",
    "title": "百舌港行商",
    "race": "human",
    "role": "merchant",
    "command": 3,
    "stewardship": 8,
    "diplomacy": 9,
    "upkeepGold": 9,
    "hireCostGold": 100,
    "injuredMonthsLeft": 0,
    "bio": "百舌港水下贸易区的老行商，袖中藏着七种族的名帖与三本不同语言的账簿。他深知哪条商路关税最轻，也深知什么时候该把一枚银币掰成两半花。",
    "trait": "八面玲珑：通晓跨族商路与关税门道，擅长低买高卖"
  },
  {
    "id": "tavern_merchant_nix",
    "name": "尼克丝·铜指",
    "title": "地精商会掮客",
    "race": "goblin",
    "role": "merchant",
    "command": 2,
    "stewardship": 5,
    "diplomacy": 7,
    "upkeepGold": 4,
    "hireCostGold": 42,
    "injuredMonthsLeft": 0,
    "bio": "地精商会里最不起眼的小掮客，却能打听到大商会都迟一步的消息。她收价不高、胃口不大，愿意替领地跑些不太见光的商路。",
    "trait": "铜板嗅觉：消息灵通，肯替庄园跑灰色买卖"
  },
  {
    "id": "tavern_priest_avril",
    "name": "艾薇尔·露叶",
    "title": "晨露城精灵药师",
    "race": "elf",
    "role": "priest",
    "command": 1,
    "stewardship": 7,
    "diplomacy": 6,
    "upkeepGold": 7,
    "hireCostGold": 82,
    "injuredMonthsLeft": 0,
    "bio": "在晨露城树冠温室与草药田里长大的精灵药师，能辨草叶晨露的细微药性。她为伤病者调制药剂，也为领民祈念大地母神的生机。",
    "trait": "百草回春：擅疗伤制药与净化，能安抚伤病者的恐惧"
  },
  {
    "id": "tavern_priest_oswin",
    "name": "奥斯温·灰烬",
    "title": "高地亡语执事",
    "race": "undead",
    "role": "priest",
    "command": 4,
    "stewardship": 6,
    "diplomacy": 4,
    "upkeepGold": 5,
    "hireCostGold": 55,
    "injuredMonthsLeft": 0,
    "bio": "来自诺瑟理旧高地的一位亡语执事——早在亡灵诸邦北徙中部地峡之前，他便已守在墓园边，生前是牧羊人，死后仍保留着对待亡者与生者同样的耐心。他熟悉魂火仪典与净化祷文，身上总带着骨灰与苦艾的气味。",
    "trait": "生死双礼：通晓亡灵仪典与净化法术，能安抚生者与死者"
  },
  {
    "id": "tavern_priest_scarlet",
    "name": "贝亚特丽丝·绯袍",
    "title": "黄昏修道院红衣祭司",
    "race": "human",
    "role": "priest",
    "command": 3,
    "stewardship": 6,
    "diplomacy": 10,
    "upkeepGold": 13,
    "hireCostGold": 155,
    "injuredMonthsLeft": 0,
    "bio": "黄昏修道院少数获准披绯红祭袍的高阶祭司，谨守圣加兰黄昏后的守夜旧约，常年在列强宫廷间斡旋调停。她言辞温和却寸步不让，对邪教渗透与魔女阴谋有着近乎本能的警觉。",
    "trait": "红衣调停：外交斡旋与危机预警俱佳，能安抚诸侯与信众"
  }
]

const EVENT_LIBRARY: Array = [
  {
    "event": {
      "id": "evt_spring_sowing",
      "category": "economy",
      "title": "初春开犁",
      "seasonTag": "春耕",
      "description": "残雪顺着田垄退去，庄园与附庸村庄的黑土在春雨里泛出油亮光泽。农官捧着种子册子来请示：是拨钱置办良种农具，还是征发青壮抢抓农时？",
      "choices": [
        {
          "id": "invest_seed",
          "label": "拨付良种与农具，全力春耕",
          "hint": "花 15 金与 2 套工具，换一季踏实粮仓",
          "cost": {
            "gold": 15,
            "tools": 2
          },
          "outcome": {
            "resourceDelta": {
              "food": 30
            },
            "orderDelta": 2,
            "moraleDelta": 2,
            "summaryText": "新犁翻开的黑土一望无际，农妇们把良种撒进垄沟，连田埂上的孩子都学会了数秧。"
          }
        },
        {
          "id": "mobilize_peasants",
          "label": "征发青壮，亲耕督农",
          "hint": "不费金库，但领民要出力气",
          "outcome": {
            "resourceDelta": {
              "food": 18
            },
            "orderDelta": -1,
            "moraleDelta": 1,
            "summaryText": "领主亲自扶犁走过田头，青壮们咬紧牙关抢完了播种，只是夜里多了几声抱怨。"
          }
        },
        {
          "id": "expand_herb_plot",
          "label": "改种草药与豆菽，养地备荒",
          "hint": "少收口粮，换草药与长久地力",
          "cost": {
            "gold": 10
          },
          "outcome": {
            "resourceDelta": {
              "herbs": 6,
              "food": 8
            },
            "orderDelta": 1,
            "summaryText": "庄园东侧的坡地改成了草药畦，豆菽的根瘤悄悄把贫田养得松软。"
          }
        }
      ]
    },
    "minTurn": 2,
    "repeatable": true,
    "season": "spring"
  },
  {
    "event": {
      "id": "evt_summer_irrigation",
      "category": "economy",
      "title": "盛夏抗旱",
      "seasonTag": "水利",
      "description": "梅雨刚过又连日曝晒，河渠水位一天低过一天，稻田边缘裂开细纹。邻村来借水车，庄园的工匠则提议趁旱修渠、把水引进高处田垄。",
      "choices": [
        {
          "id": "dig_canal",
          "label": "兴工开挖引水渠",
          "hint": "花 20 金与 10 方木材，换此后多年稳产",
          "cost": {
            "gold": 20,
            "wood": 10
          },
          "outcome": {
            "resourceDelta": {
              "food": 28
            },
            "orderDelta": 2,
            "summaryText": "新渠引来的河水漫过稻田，龟裂的田垄重新泛起青色，连下游村庄也来道谢。"
          }
        },
        {
          "id": "rent_waterwheels",
          "label": "向商会租借水车",
          "hint": "花 25 金应急提水，快是快，却不留家底",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "resourceDelta": {
              "food": 22
            },
            "orderDelta": 1,
            "summaryText": "几架包铁水车吱呀转了一月，硬是把最缺水的高田从旱情里抢了回来。"
          }
        },
        {
          "id": "wait_for_rain",
          "label": "设坛祈雨，压缩用水",
          "hint": "听天由命，民心的弦绷得很紧",
          "outcome": {
            "resourceDelta": {
              "food": 8
            },
            "orderDelta": -2,
            "moraleDelta": -1,
            "summaryText": "祭司在晒裂的田头念了三天祷文，云层只肯落下几场毛毛雨，人心也跟着发干。"
          }
        }
      ]
    },
    "minTurn": 4,
    "repeatable": true,
    "season": "summer"
  },
  {
    "event": {
      "id": "evt_autumn_harvest",
      "category": "economy",
      "title": "金秋丰年",
      "seasonTag": "秋收",
      "description": "今年雨水匀停，麦穗压弯了田埂，谷仓堆到了梁顶。各地粮商却趁机压价，庄园里有人主张趁丰年储粮，也有人劝领主开仓粜粮换金。",
      "choices": [
        {
          "id": "store_grain",
          "label": "晾晒入仓，充实军粮",
          "hint": "花 10 金请人修仓，把丰年攥在手里",
          "cost": {
            "gold": 10
          },
          "outcome": {
            "resourceDelta": {
              "food": 45
            },
            "orderDelta": 2,
            "summaryText": "新谷在晒场上铺成金色海浪，修葺一新的仓廪被填得严丝合缝。"
          }
        },
        {
          "id": "sell_grain",
          "label": "开仓粜粮，落袋为安",
          "hint": "出 20 石新粮，换回 50 金现钱",
          "cost": {
            "food": 20
          },
          "outcome": {
            "resourceDelta": {
              "gold": 50
            },
            "orderDelta": 1,
            "summaryText": "粮车排着长队驶出庄门，金库添了分量，庄里的气氛也轻快起来。"
          }
        },
        {
          "id": "harvest_festival",
          "label": "设秋收宴与祭典，与民同庆",
          "hint": "花 10 金与 10 石粮，换治安、士气与声望",
          "cost": {
            "gold": 10,
            "food": 10
          },
          "outcome": {
            "orderDelta": 4,
            "moraleDelta": 3,
            "reputationDelta": 3,
            "summaryText": "篝火在谷场烧到半夜，麦酒香气顺着官道飘出很远，连邻邦商旅都记住了庄园的名字。"
          }
        }
      ]
    },
    "minTurn": 5,
    "repeatable": true,
    "season": "autumn"
  },
  {
    "event": {
      "id": "evt_winter_snowstorm",
      "category": "economy",
      "title": "严冬雪灾",
      "seasonTag": "雪灾",
      "description": "朔风卷着鹅毛大雪压塌了几间村舍，通往矿场的官道被齐腰深雪埋住。村庄长老踏雪来求援，军需官则提醒：粮仓与柴薪都要撑到开春。",
      "choices": [
        {
          "id": "open_granary",
          "label": "开仓赈济、发放柴炭",
          "hint": "出 25 石粮与 10 方木，换领民熬过寒冬",
          "cost": {
            "food": 25,
            "wood": 10
          },
          "outcome": {
            "orderDelta": 4,
            "moraleDelta": 3,
            "reputationDelta": 3,
            "summaryText": "热粥与炭火送进每一户塌屋，雪停时庄园门口多了几串脚印，那是来道谢的村民。"
          }
        },
        {
          "id": "clear_roads",
          "label": "雇人清雪，抢通商道",
          "hint": "花 20 金雇工，让粮车与矿车重新上路",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "food": 10
            },
            "orderDelta": 2,
            "summaryText": "清雪队喊着号子把官道掘开，滞留在岭外的粮车终于碾着残雪进了庄园。"
          }
        },
        {
          "id": "hunker_down",
          "label": "闭门自守，各自熬冬",
          "hint": "省下钱粮，但村舍与人心都会受损",
          "outcome": {
            "civiliansDelta": -3,
            "orderDelta": -2,
            "moraleDelta": -2,
            "summaryText": "庄门紧闭了一整个雪季，冻塌的屋角与心头的怨气一起埋进了融雪里。"
          }
        }
      ]
    },
    "minTurn": 3,
    "repeatable": true,
    "season": "winter"
  },
  {
    "event": {
      "id": "evt_winter_army_food",
      "category": "military",
      "title": "军粮告急",
      "seasonTag": "军需",
      "description": "严冬行军补给倍增，军需官捧着空空如也的粮册站在阶下：军团存粮只够半月，若再落一场大雪，哨卡与出征部队都要断炊。",
      "choices": [
        {
          "id": "buy_grain",
          "label": "持金购粮，急调邻镇余粮",
          "hint": "花 45 金换 40 石军粮，稳军心也稳边关",
          "cost": {
            "gold": 45
          },
          "outcome": {
            "resourceDelta": {
              "food": 40
            },
            "moraleDelta": 2,
            "summaryText": "满载粮袋的车队顶着寒风驶入营门，伙房重新升起白汽，哨兵们的脸色暖了回来。"
          }
        },
        {
          "id": "requisition_grain",
          "label": "向村庄征发军粮",
          "hint": "不花钱，但领民的脸色不会好看",
          "outcome": {
            "resourceDelta": {
              "food": 25
            },
            "orderDelta": -2,
            "moraleDelta": 1,
            "summaryText": "军士挨户收粮，村庄的粮缸见了底，军营的灶台却重新冒起了炊烟。"
          }
        },
        {
          "id": "halve_ration",
          "label": "削减军团口粮，勒紧腰带",
          "hint": "保住仓廪，军心却要打折",
          "outcome": {
            "moraleDelta": -4,
            "orderDelta": -1,
            "summaryText": "士兵们把干粮掰成两半，寒风里的抱怨从营帐一直传到领主耳中。"
          }
        }
      ]
    },
    "minTurn": 5,
    "repeatable": true,
    "season": "winter"
  },
  {
    "event": {
      "id": "evt_iron_mine_deep_vein",
      "category": "economy",
      "title": "铁矿场深层富脉",
      "seasonTag": "矿务",
      "description": "铁矿场矿道深处传来清脆凿击回声，老矿工举着矿灯说碰上了少见的富矿脉。矿壁泛着暗红金属光泽，可越往深处，塌方与积水的隐患也越重。",
      "choices": [
        {
          "id": "dig_deep_vein",
          "label": "加派矿工、架设绞盘深挖",
          "hint": "花 20 金与 2 套工具，换大批金属与石料",
          "cost": {
            "gold": 20,
            "tools": 2
          },
          "outcome": {
            "resourceDelta": {
              "metal": 24,
              "stone": 8
            },
            "orderDelta": 1,
            "summaryText": "绞盘吱呀作响，一筐筐暗红矿石被拖出矿口，铁匠铺的炉火连夜旺了三分。"
          }
        },
        {
          "id": "brace_tunnel",
          "label": "先加固矿道，稳妥开采",
          "hint": "费 15 方木与 10 方石，收益稍薄却少生祸端",
          "cost": {
            "wood": 15,
            "stone": 10
          },
          "outcome": {
            "resourceDelta": {
              "metal": 16,
              "stone": 12
            },
            "summaryText": "粗壮坑木撑住了新矿道，矿工们安心挥镐，塌方与伤亡都被挡在了外面。"
          }
        },
        {
          "id": "sell_claim",
          "label": "把矿脉消息卖给商会",
          "hint": "不冒矿难风险，换一笔现钱与商会人情",
          "outcome": {
            "resourceDelta": {
              "gold": 40
            },
            "reputationDelta": 2,
            "summaryText": "商会派来的勘察员围着矿口转了三圈，留下一袋定金与一句体面的承诺。"
          }
        }
      ]
    },
    "minTurn": 3,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_gold_mine_placer",
      "category": "economy",
      "title": "金矿场的砂金潮",
      "seasonTag": "金脉",
      "description": "一场山洪冲开了金矿场下游的旧河床，晨光下溪底闪着一大片细碎金光。消息像长了翅膀，附近村镇的淘金客已经扛着木盘往这边赶来。",
      "choices": [
        {
          "id": "mine_placer",
          "label": "组织矿工正式采金",
          "hint": "出 2 套工具，换一笔干净利落的金库进项",
          "cost": {
            "tools": 2
          },
          "outcome": {
            "resourceDelta": {
              "gold": 55
            },
            "orderDelta": 1,
            "summaryText": "矿工们用溜槽淘出成袋砂金，熔炉里的金锭在黄昏时映红了整间库房。"
          }
        },
        {
          "id": "tax_gold_panners",
          "label": "放民淘金，按成抽税",
          "hint": "细水长流，也借机招揽流民",
          "outcome": {
            "resourceDelta": {
              "gold": 30
            },
            "civiliansDelta": 4,
            "orderDelta": -1,
            "summaryText": "溪边挤满了淘金客，税吏的账本记个不停，只是夜里多了些争抢地界的口角。"
          }
        },
        {
          "id": "guard_secret",
          "label": "封锁矿场，秘而不宣",
          "hint": "花 15 金布防，保住金脉不外流",
          "cost": {
            "gold": 15
          },
          "outcome": {
            "resourceDelta": {
              "gold": 25
            },
            "orderDelta": 2,
            "summaryText": "民兵在溪口立起拒马，淘金客们骂骂咧咧散去，矿山重新安静下来。"
          }
        }
      ]
    },
    "minTurn": 6,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_silver_mine_dispute",
      "category": "economy",
      "title": "银矿场的分润之争",
      "seasonTag": "银矿",
      "description": "银矿场本月出银颇丰，矿工们却因工钱分成与邻村争地闹得不可开交。地精商会的人也凑了过来，表示愿意整租矿场、包销银锭。",
      "choices": [
        {
          "id": "arbitrate_silver",
          "label": "公断分润，兼收银铁之利",
          "hint": "花 15 金请公证人，换银矿与金属双收",
          "cost": {
            "gold": 15
          },
          "outcome": {
            "resourceDelta": {
              "gold": 30,
              "metal": 10
            },
            "orderDelta": 2,
            "reputationDelta": 2,
            "summaryText": "领主亲自坐堂算清每一笔工钱，矿工与村民各自领了文书，银锭与铁料一同入库。"
          }
        },
        {
          "id": "suppress_miners",
          "label": "派兵弹压，强行定份",
          "hint": "不花钱压住场面，但怨气会记在心里",
          "outcome": {
            "resourceDelta": {
              "gold": 20
            },
            "orderDelta": -2,
            "moraleDelta": -2,
            "summaryText": "矿场暂时安静了，可矿工们收工后总爱聚在酒馆角落，低声数落领主的名字。"
          }
        },
        {
          "id": "lease_silver_mine",
          "label": "将矿场租给商会包销",
          "hint": "省心收租，顺便换些宝石商货",
          "outcome": {
            "resourceDelta": {
              "gold": 25,
              "gems": 1
            },
            "reputationDelta": 2,
            "summaryText": "地精商会的账房在矿口搭起木棚，银锭装上卡车，留下一份齐整的租金。"
          }
        }
      ]
    },
    "minTurn": 5,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_mana_crystal_flux",
      "category": "economy",
      "title": "魔晶矿的蓝光异动",
      "seasonTag": "魔晶",
      "description": "魔晶矿深处的矿壁一夜之间生出成片湛蓝晶簇，冷光把矿道照得如同月夜。随行法师说这是魔能潮汐外溢的良机，也可能是矿脉不稳的征兆。",
      "choices": [
        {
          "id": "full_harvest",
          "label": "趁晶簇未散，全力采集",
          "hint": "出 2 套工具，换一批珍贵魔法材料",
          "cost": {
            "tools": 2
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 14
            },
            "orderDelta": -1,
            "summaryText": "矿工戴着厚皮手套把晶簇一块块撬下，蓝光在箩筐里堆成小山，矿道里却隐隐发寒。"
          }
        },
        {
          "id": "seal_arcane",
          "label": "请法师封存晶脉，稳步采掘",
          "hint": "花 25 金布设镇纹，少采一些却更安稳",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 8
            },
            "orderDelta": 1,
            "reputationDelta": 2,
            "summaryText": "法师沿着矿壁刻下稳定符文，蓝光收敛成一条温顺的脉络，矿脉不再狂躁。"
          }
        },
        {
          "id": "sell_fritz_sample",
          "label": "把魔晶样本卖给弗利茨工坊",
          "hint": "出 2 份魔材换 40 金与工具，也换共和国人情",
          "cost": {
            "magicMaterials": 2
          },
          "outcome": {
            "resourceDelta": {
              "gold": 40,
              "tools": 1
            },
            "reputationDelta": 3,
            "summaryText": "弗利茨的采买代表捧着晶簇样本连声称奇，留下的金币与工具都盖着共和国徽记。"
          }
        }
      ]
    },
    "minTurn": 7,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_spice_estate_caravan",
      "category": "economy",
      "title": "香料庄园的远洋商船",
      "seasonTag": "香料",
      "description": "香料庄园里豆蔻与香脂成熟，安纳拉香料贸易联盟的商船顺着暖风靠岸。船长捻着胡须开价，既愿现银收购，也愿用宝石与精炼器具易货。",
      "choices": [
        {
          "id": "trade_spice_cash",
          "label": "现银交易，整批出货",
          "hint": "花 20 金雇工收割熏制，换宝石与金币",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "gems": 8,
              "gold": 25
            },
            "summaryText": "一船香料在码头上过了秤，银币与宝石叮当落进钱箱，海风里都是辛香。"
          }
        },
        {
          "id": "local_refine_spice",
          "label": "本地精炼，留利庄园",
          "hint": "出 2 套工具与 10 方木搭蒸坊，赚得更厚",
          "cost": {
            "tools": 2,
            "wood": 10
          },
          "outcome": {
            "resourceDelta": {
              "gems": 12,
              "gold": 10
            },
            "orderDelta": 1,
            "summaryText": "新搭的蒸坊冒出腾腾白汽，精炼香脂装进锡罐，价钱比粗货翻了不止一倍。"
          }
        },
        {
          "id": "seize_smuggled_spice",
          "label": "严查走私，没入私货",
          "hint": "不花本钱，换一笔罚没金与秩序",
          "outcome": {
            "resourceDelta": {
              "gold": 15
            },
            "orderDelta": 2,
            "reputationDelta": 2,
            "summaryText": "巡逻队在礁石后截下一船无税私货，罚没的金币入库，海商也知道了庄园的规矩。"
          }
        }
      ]
    },
    "minTurn": 9,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_forge_weapon_surge",
      "category": "economy",
      "title": "锻造厂的炉火",
      "seasonTag": "锻造",
      "description": "锻造厂新换的风箱鼓得炉火雪白，匠师们围着铁砧请命：是增开炉膛、趁势多打兵器，还是精研淬火手艺，或者转产农具安抚乡里？",
      "choices": [
        {
          "id": "full_furnace",
          "label": "增开炉膛，赶制军械",
          "hint": "投 16 金属与 10 方木，换 8 批武器",
          "cost": {
            "metal": 16,
            "wood": 10
          },
          "outcome": {
            "resourceDelta": {
              "weapons": 8
            },
            "moraleDelta": 2,
            "summaryText": "炉膛齐齐点燃，铁锤声从清晨响到深夜，一批批枪管与刀刃被码上军械架。"
          }
        },
        {
          "id": "master_temper",
          "label": "延请老师傅改良淬火",
          "hint": "花 25 金与 8 金属，换精良武器与工具",
          "cost": {
            "gold": 25,
            "metal": 8
          },
          "outcome": {
            "resourceDelta": {
              "weapons": 6,
              "tools": 2
            },
            "reputationDelta": 2,
            "summaryText": "新淬出的钢刃泛着青蓝寒光，试斩的草席断成两截，围观工匠齐声喝彩。"
          }
        },
        {
          "id": "forge_plowshares",
          "label": "转产农具与铁锅，安抚乡里",
          "hint": "出 8 金属，换工具与粮食",
          "cost": {
            "metal": 8
          },
          "outcome": {
            "resourceDelta": {
              "tools": 5,
              "food": 8
            },
            "orderDelta": 2,
            "summaryText": "炉火改打犁铧与铁锅，田间与灶台都添了新家伙，村庄里传出久违的笑声。"
          }
        }
      ]
    },
    "minTurn": 5,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_alchemy_breakthrough",
      "category": "economy",
      "title": "炼金室的银绿莹光",
      "seasonTag": "炼金",
      "description": "炼金室的药釜里忽然浮起一层银绿莹光，年轻药师惊呼提纯成功。是继续投入珍材钻研新方，还是先把成药送到病患与军中？",
      "choices": [
        {
          "id": "fund_research",
          "label": "投入重本，钻研新萃取法",
          "hint": "花 30 金与 8 捆草药，换魔材与草药突破",
          "cost": {
            "gold": 30,
            "herbs": 8
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 8,
              "herbs": 6
            },
            "reputationDelta": 2,
            "summaryText": "新的萃取法让药釜连出三炉好料，药师们把配比誊进羊皮册，视若珍宝。"
          }
        },
        {
          "id": "healing_tonic",
          "label": "熬制伤药与防疫汤剂",
          "hint": "出 10 捆草药，换治安、士气与诊金",
          "cost": {
            "herbs": 10
          },
          "outcome": {
            "resourceDelta": {
              "gold": 20
            },
            "orderDelta": 3,
            "moraleDelta": 2,
            "summaryText": "药香从炼金室一路飘到村口，伤患与老人都领到了热腾腾的汤剂，庄里久违地没了呻吟。"
          }
        },
        {
          "id": "army_elixir",
          "label": "调配军中提神药剂",
          "hint": "出 8 草药与 4 魔材，换军团士气与工具",
          "cost": {
            "herbs": 8,
            "magicMaterials": 4
          },
          "outcome": {
            "resourceDelta": {
              "tools": 2
            },
            "moraleDelta": 4,
            "summaryText": "小瓶药剂发到各营，夜哨与急行军时再没人打瞌睡，军需官说这比一箱酒还管用。"
          }
        }
      ]
    },
    "minTurn": 7,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_goblin_caravan",
      "category": "economy",
      "title": "地精商队的铁皮车队",
      "seasonTag": "商旅",
      "description": "一队挂着铜齿轮旗的地精商队碾过庄园官道，铁皮棚车冒着白汽。领队称车上有赫利阿城的工具、枪械零件与魔材，只收硬通货，也接受生意人式的讨价还价。",
      "choices": [
        {
          "id": "open_trade",
          "label": "开放关市，抽税互易",
          "hint": "细水长流：收一笔商税，也让本地商路活络起来",
          "outcome": {
            "resourceDelta": {
              "gold": 25,
              "tools": 2
            },
            "reputationDelta": 2,
            "orderDelta": 1,
            "summaryText": "地精车队留下关税与几箱工具，庄园市集久违地热闹了一回。"
          }
        },
        {
          "id": "buy_supplies",
          "label": "重金吃下工械与军需",
          "hint": "掏 45 金换工具、武器与魔材，短期肉痛、仓廪渐实",
          "cost": {
            "gold": 45
          },
          "outcome": {
            "resourceDelta": {
              "tools": 4,
              "weapons": 4,
              "magicMaterials": 2
            },
            "moraleDelta": 2,
            "summaryText": "铁皮棚车卸下成箱器械与枪管，地精掂着金币满意离去。"
          }
        },
        {
          "id": "refuse_caravan",
          "label": "以治安为由逐出官道",
          "hint": "不沾外族商队的是非，维持旧日秩序",
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": -1,
            "summaryText": "关卡的拒马拦下了车队，庄园少了一笔横财，也少了外事纠葛。"
          }
        }
      ]
    },
    "minTurn": 2,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_workshop_tool_order",
      "category": "economy",
      "title": "工坊的工具订单",
      "seasonTag": "工坊",
      "description": "弗利茨商会与邻近矿场同时送来订单，都要一批结实耐用的铁制工具。工坊的木料与金属只够赶一边，掌柜请你定夺。",
      "choices": [
        {
          "id": "take_tool_order",
          "label": "接单赶工，先收定金",
          "hint": "投 12 方木与 6 金属，换工具与金币",
          "cost": {
            "wood": 12,
            "metal": 6
          },
          "outcome": {
            "resourceDelta": {
              "tools": 6,
              "gold": 30
            },
            "reputationDelta": 2,
            "summaryText": "刨花与铁屑堆满了工坊角落，新工具装箱贴上徽记，定金的钱袋也沉甸甸的。"
          }
        },
        {
          "id": "keep_tools_local",
          "label": "留作自用，先喂饱自家矿林",
          "hint": "少赚一笔钱，让庄园采集更顺手",
          "cost": {
            "wood": 8,
            "metal": 4
          },
          "outcome": {
            "resourceDelta": {
              "tools": 5
            },
            "orderDelta": 1,
            "summaryText": "新工具直接发到矿场与林场，斧刃与铁镐翻飞，领民的干活动作利落了许多。"
          }
        },
        {
          "id": "decline_tool_order",
          "label": "婉拒订单，不误农时",
          "hint": "保住人手，把心思留给田垄",
          "outcome": {
            "orderDelta": 1,
            "reputationDelta": 1,
            "summaryText": "掌柜客气地回绝了急单，工匠们得以按时回家抢收，田里没耽误一垄庄稼。"
          }
        }
      ]
    },
    "minTurn": 4,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_border_bandits",
      "category": "military",
      "title": "边境盗匪的烽烟",
      "seasonTag": "边患",
      "description": "黄昏时分，庄园的商队在青石坳遭到一伙蒙面劫匪伏击，车夫死伤数人，货物被劫走大半。逃回的伙计说，匪徒用的竟是制式栓动步枪。",
      "choices": [
        {
          "id": "pursue_bandits",
          "label": "派兵追击，夺回货物",
          "hint": "需至少 30 兵力；胜则连本带利追回，威震四野",
          "requiresMinArmySize": 30,
          "outcome": {
            "resourceDelta": {
              "gold": 25,
              "weapons": 2
            },
            "orderDelta": 3,
            "moraleDelta": 3,
            "reputationDelta": 3,
            "summaryText": "追兵在暮色里咬住劫匪的尾巴，被劫货物大半夺回，匪首的步枪挂上了庄园门柱。"
          }
        },
        {
          "id": "pay_bandit_ransom",
          "label": "付赎金赎回人货",
          "hint": "花 25 金消灾，货物只回来一小半",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "orderDelta": 1,
            "moraleDelta": -1,
            "summaryText": "赎金装进麻袋送进林子，车夫们带着半车残货平安归来，庄园里却都憋着一口气。"
          }
        },
        {
          "id": "fortify_watch",
          "label": "加固哨卡，张榜缉凶",
          "hint": "出 10 方木设路障，先稳住防线与人心",
          "cost": {
            "wood": 10
          },
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 1,
            "summaryText": "官道两侧立起原木哨卡，火把彻夜不熄，过往商旅总算敢在庄园投宿了。"
          }
        }
      ]
    },
    "minTurn": 3,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_ancient_ruins",
      "category": "world",
      "title": "荒丘下的圣加兰遗迹",
      "seasonTag": "遗迹",
      "description": "暴雨冲开了北麓荒丘的土层，露出一道刻满加兰语符文的石门。石缝里透出微弱蓝光，也透出某种被惊扰的、古老而冰冷的呼吸。",
      "choices": [
        {
          "id": "explore_ruins",
          "label": "派小队下探遗迹",
          "hint": "需至少 20 兵力；遗物与魔材就在门后，守卫从不讲情面",
          "requiresMinArmySize": 20,
          "outcome": {
            "resourceDelta": {
              "relics": 2,
              "magicMaterials": 4,
              "gold": 20
            },
            "reputationDelta": 4,
            "moraleDelta": 2,
            "storyFlag": "flag:ruin_delved",
            "summaryText": "石门后的甬道布满机关，小队踏过残骸，带回两件圣加兰遗物与一箱魔晶碎片。"
          }
        },
        {
          "id": "hire_ruin_guides",
          "label": "重金聘隐秘学者与向导",
          "hint": "花 35 金买通暗道，少流血也少些险",
          "cost": {
            "gold": 35
          },
          "outcome": {
            "resourceDelta": {
              "relics": 1,
              "magicMaterials": 2
            },
            "reputationDelta": 2,
            "storyFlag": "flag:sage_guided",
            "summaryText": "向导带着小队绕开最凶险的守卫，从侧室取出遗物与魔材，学者们的渡鸦衔走了拓片。"
          }
        },
        {
          "id": "seal_ruins",
          "label": "以石封门、设岗看守",
          "hint": "稳妥持重，免生祸端",
          "outcome": {
            "orderDelta": 2,
            "summaryText": "巨石重新盖住裂口，蓝光沉入黑暗，岗哨的火把在荒丘上亮了一夜。"
          }
        }
      ]
    },
    "minTurn": 6
  },
  {
    "event": {
      "id": "evt_general_loyalty",
      "category": "politics",
      "title": "雪夜投奔的老兵",
      "seasonTag": "将领",
      "description": "风雪夜里，一名披旧军氅的汉子单骑来到庄门前，解下佩剑放在阶上。他自称北方边军旧尉，因不愿克扣军粮而解甲，愿在新的旗帜下效死力。",
      "choices": [
        {
          "id": "welcome_general",
          "label": "备酒接风，授以军职",
          "hint": "花 30 金安家置甲，得一员知兵之将",
          "cost": {
            "gold": 30
          },
          "outcome": {
            "grantCharacter": {
              "id": "evt_char_karl_ironoath",
              "name": "卡尔·铁誓",
              "title": "雪原来的老兵",
              "race": "human",
              "role": "general",
              "command": 7,
              "stewardship": 4,
              "diplomacy": 4,
              "upkeepGold": 10,
              "hireCostGold": 95,
              "injuredMonthsLeft": 0,
              "bio": "在北方边军服役十余年的老校尉，因不愿参与克扣军粮的勾当而解甲。他带着一柄缺口长剑与半卷军阵图，愿在新的旗帜下重新列阵。",
              "trait": "老兵之誓：临阵不乱，擅以少兵守险与夜袭"
            },
            "reputationDelta": 3,
            "moraleDelta": 2,
            "summaryText": "老兵在军旗下单膝跪地，接过庄园徽章，校场上的口令声从此多了一分铁味。"
          }
        },
        {
          "id": "test_general",
          "label": "设校场比试，以武定去留",
          "hint": "需至少 20 兵力；当面验过斤两再收归麾下",
          "requiresMinArmySize": 20,
          "outcome": {
            "grantCharacter": {
              "id": "evt_char_karl_ironoath",
              "name": "卡尔·铁誓",
              "title": "雪原来的老兵",
              "race": "human",
              "role": "general",
              "command": 7,
              "stewardship": 4,
              "diplomacy": 4,
              "upkeepGold": 10,
              "hireCostGold": 95,
              "injuredMonthsLeft": 0,
              "bio": "在北方边军服役十余年的老校尉，因不愿参与克扣军粮的勾当而解甲。他带着一柄缺口长剑与半卷军阵图，愿在新的旗帜下重新列阵。",
              "trait": "老兵之誓：临阵不乱，擅以少兵守险与夜袭"
            },
            "orderDelta": 1,
            "moraleDelta": 4,
            "summaryText": "老兵以一敌三仍稳稳站定，收剑入鞘时只说了一句“愿听调遣”，营中无不心服。"
          }
        },
        {
          "id": "send_away_general",
          "label": "赠以盘缠，礼送出境",
          "hint": "不惹旧军是非，也算全了一份体面",
          "outcome": {
            "reputationDelta": 1,
            "orderDelta": 1,
            "summaryText": "一袋干粮与几枚金币送走了雪夜来客，那串马蹄印很快被新雪盖住。"
          }
        }
      ]
    },
    "minTurn": 8
  },
  {
    "event": {
      "id": "evt_assassination_plot",
      "category": "military",
      "title": "廊柱后的匕首",
      "seasonTag": "刺客",
      "description": "夜宴散后，卫兵在领主书房的窗台发现一枚刻着魔女家徽的银针，针尖淬着无味的黑液。账房同时失踪了一名抄写员——有人已经把刀递到了你的鼻尖前。",
      "choices": [
        {
          "id": "tighten_guard",
          "label": "全宅戒严、彻查内奸",
          "hint": "花 30 金换安稳，刺客未必落网",
          "cost": {
            "gold": 30
          },
          "outcome": {
            "orderDelta": 3,
            "reputationDelta": 2,
            "assassinationRisk": 0.04,
            "summaryText": "书房换上新锁，廊柱后添了暗哨，庄园的空气绷紧了一整个寒冬。"
          }
        },
        {
          "id": "bait_assassin",
          "label": "将计就计、亲设诱饵",
          "hint": "以身作饵或能揪出幕后主使，但匕首不认主角光环",
          "outcome": {
            "assassinationRisk": 0.22,
            "reputationDelta": 4,
            "orderDelta": 2,
            "storyFlag": "flag:witch_baited",
            "summaryText": "夜宴的灯烛按旧例点亮，领主坐在明处，暗处的弓弦也悄悄上紧。"
          }
        },
        {
          "id": "purge_nobles",
          "label": "借机清洗可疑贵族",
          "hint": "宁可错杀，也不留后患；人心会记住血迹",
          "outcome": {
            "resourceDelta": {
              "gold": 25
            },
            "orderDelta": -4,
            "reputationDelta": -5,
            "assassinationRisk": 0.1,
            "summaryText": "几户旧族一夜之间换了门楣，抄没的钱财入库，庄园里的目光却更冷了。"
          }
        }
      ]
    },
    "minTurn": 10
  },
  {
    "event": {
      "id": "evt_mercenary_unpaid",
      "category": "military",
      "title": "佣兵营地的欠饷鼓噪",
      "seasonTag": "佣兵",
      "description": "驻扎在庄园外营地的佣兵们把刀插在桌上，鼓噪着要补发拖欠的军饷。佣兵队长倒是客气，只说弟兄们把命押在这里，总不能连麦酒都赊账。",
      "choices": [
        {
          "id": "pay_bonus",
          "label": "补发军饷并加一顿酒肉",
          "hint": "花 40 金与 10 石粮，换一群肯替你挡刀的亡命徒",
          "cost": {
            "gold": 40,
            "food": 10
          },
          "outcome": {
            "moraleDelta": 4,
            "orderDelta": 2,
            "summaryText": "金币与麦酒一起摆上长桌，营地里的刀重新插回了刀鞘。"
          }
        },
        {
          "id": "quell_mercs",
          "label": "以庄园卫队列阵弹压",
          "hint": "需至少 40 兵力；压得住便立威，压不住便是哗变",
          "requiresMinArmySize": 40,
          "outcome": {
            "resourceDelta": {
              "gold": 15
            },
            "orderDelta": 2,
            "moraleDelta": 2,
            "summaryText": "卫队列阵围住营地，鼓噪声在枪口下渐渐低了下去，佣兵队长交出几箱抵账的旧械。"
          }
        },
        {
          "id": "promise_spoils",
          "label": "许以战利品分成、延后支付",
          "hint": "把账推到下一场胜仗，短期无碍、军心打折",
          "outcome": {
            "resourceDelta": {
              "gold": 15
            },
            "orderDelta": -1,
            "moraleDelta": -2,
            "summaryText": "佣兵队长签下分成字据，刀是收起了，眼底的算计却没散。"
          }
        }
      ]
    },
    "minTurn": 7,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_exiled_noble",
      "category": "politics",
      "title": "雨夜叩门的流亡贵族",
      "seasonTag": "流亡",
      "description": "一个满身泥水的年轻人自称弗利茨帝党余波中失势的男爵，带着半枚裂开的家族印戒投奔庄园。他愿以治政之才换一块立足之地，但邻国的密探或许正沿着他的脚印追来。",
      "choices": [
        {
          "id": "shelter_noble",
          "label": "收留并授以政务",
          "hint": "花 25 金置办居所，得一员通晓列国礼制的能臣",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "grantCharacter": {
              "id": "evt_char_cedric_greyrose",
              "name": "塞德里克·灰蔷薇",
              "title": "流亡男爵",
              "race": "human",
              "role": "steward",
              "command": 5,
              "stewardship": 7,
              "diplomacy": 8,
              "upkeepGold": 10,
              "hireCostGold": 120,
              "injuredMonthsLeft": 0,
              "bio": "弗利茨帝党余波中被夺去封地的男爵，熟知列国宫廷礼数与税制。他在雨夜叩门，只求一处可施展抱负的领地，也带来一叠尚未失效的旧日名帖。",
              "trait": "旧族名帖：外交周旋与地方治理皆通，擅在诸侯间斡旋"
            },
            "reputationDelta": 4,
            "orderDelta": 1,
            "storyFlag": "flag:cedric_sheltered",
            "summaryText": "流亡男爵在书房里展开旧日名帖，庄园从此多了一双看得懂列国宫廷的眼睛。"
          }
        },
        {
          "id": "send_away_noble",
          "label": "赠以盘缠，礼送出境",
          "hint": "花 10 金，不结怨也不惹祸",
          "cost": {
            "gold": 10
          },
          "outcome": {
            "reputationDelta": 2,
            "orderDelta": 1,
            "summaryText": "一袋干粮与几枚金币送走了流亡者，雨夜里那串脚印渐渐没入官道。"
          }
        },
        {
          "id": "hand_over_noble",
          "label": "扣押献予邻国换赏",
          "hint": "赏金与好感唾手可得，只是江湖会记住这场交易",
          "outcome": {
            "resourceDelta": {
              "gold": 35
            },
            "reputationDelta": -4,
            "orderDelta": 1,
            "summaryText": "密探带走年轻人，留下赏金与一句意味深长的道谢，庄园的厅堂却安静得有些冷。"
          }
        }
      ]
    },
    "minTurn": 6
  },
  {
    "event": {
      "id": "evt_dusk_monastery",
      "category": "politics",
      "title": "黄昏修道院的灰袍客",
      "seasonTag": "教团",
      "description": "几名身披灰袍的苦修士在庄园门前静立半日，不饮不食。领头的骑士长递上修道院印信，请求在此设一处清修点，为领民祷告，也愿为庄园铲除邪祟。",
      "choices": [
        {
          "id": "allow_monastery",
          "label": "准其在庄内置点",
          "hint": "借修道院之眼盯住邪教，代价是给出一块清净地",
          "outcome": {
            "orderDelta": 3,
            "reputationDelta": 4,
            "moraleDelta": 2,
            "storyFlag": "flag:dusk_sanctuary",
            "summaryText": "灰袍客在庄园东角搭起石龛，诵经声与钟声让领民夜里睡得更安稳。"
          }
        },
        {
          "id": "investigate_monastery",
          "label": "先查底细再作打算",
          "hint": "花 15 金摸清来路，免得引狼入室",
          "cost": {
            "gold": 15
          },
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 2,
            "summaryText": "密探回报修道院印信属实，灰袍客们经查证后暂宿庄外驿亭，静候领主回音。"
          }
        },
        {
          "id": "decline_monastery",
          "label": "婉言谢绝、礼送出境",
          "hint": "领地事务不容外人插手，只是少了一双预警的眼睛",
          "outcome": {
            "orderDelta": 1,
            "reputationDelta": -1,
            "storyFlag": "flag:dusk_declined",
            "summaryText": "苦修士们行礼离去，庄园保住了清净，也错过了修道院的善意。"
          }
        }
      ]
    },
    "minTurn": 4,
    "repeatable": true
  },
  {
    "event": {
      "id": "evt_blood_cult",
      "category": "politics",
      "title": "井底的血色刻痕",
      "seasonTag": "邪教",
      "description": "村中水井一夜之间泛起淡淡铁腥，井壁被人刻下倒悬的五指符记——那是拜血教献给湮灭之神的暗号。夜里，总有蒙面人在废弃谷仓进出。",
      "choices": [
        {
          "id": "purge_cult",
          "label": "联合乡勇围剿谷仓",
          "hint": "需至少 30 兵力；趁其未成气候连根拔起",
          "requiresMinArmySize": 30,
          "outcome": {
            "resourceDelta": {
              "relics": 1,
              "gold": 15
            },
            "orderDelta": 4,
            "reputationDelta": 6,
            "moraleDelta": 2,
            "storyFlag": "flag:cult_purged",
            "summaryText": "谷仓的火光映红夜空，邪教祭坛被砸毁，血祭的器皿里滚出一件古旧圣物。"
          }
        },
        {
          "id": "watch_cult",
          "label": "放长线、顺藤摸瓜",
          "hint": "花 20 金布探，暂时容忍邪教渗入换取情报",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 3
            },
            "orderDelta": -1,
            "reputationDelta": 3,
            "storyFlag": "flag:cult_watched",
            "summaryText": "密探沿着蒙面人的脚印摸到一串名字与几箱邪术材料，只是村里的井水还不能放心喝。"
          }
        },
        {
          "id": "seal_well",
          "label": "封井迁民、请祭司净化",
          "hint": "花 20 金与 10 石粮稳妥除患，线索也就此断绝",
          "cost": {
            "gold": 20,
            "food": 10
          },
          "outcome": {
            "orderDelta": 3,
            "reputationDelta": 2,
            "moraleDelta": 1,
            "summaryText": "新井掘在村东，旧井被石灰与祷文封死，铁腥味渐渐散去。"
          }
        }
      ]
    },
    "minTurn": 8
  },
  {
    "event": {
      "id": "evt_regional_petition",
      "category": "diplomacy",
      "title": "地方诸侯的联名请愿",
      "seasonTag": "诸侯",
      "description": "你已位列地方领主，周边男爵、自治市与矿场主联名递来请愿书：要求厘定边界、共议商税，并试探你是否有资格坐上地方议事席。",
      "choices": [
        {
          "id": "convene_council",
          "label": "设议事席，与诸侯共定商税",
          "hint": "花 30 金与 15 石粮办会，换声望与秩序",
          "cost": {
            "gold": 30,
            "food": 15
          },
          "outcome": {
            "resourceDelta": {
              "gems": 2
            },
            "reputationDelta": 6,
            "orderDelta": 2,
            "summaryText": "议事厅里烛火通明，诸侯们在一纸盟约上按下印戒，地方商路从此有了明文规矩。"
          }
        },
        {
          "id": "show_force",
          "label": "陈兵边界，以军威压服诸侯",
          "hint": "需至少 80 兵力；不费金库，却要诸侯服软",
          "requiresMinArmySize": 80,
          "outcome": {
            "resourceDelta": {
              "gold": 20
            },
            "reputationDelta": 3,
            "orderDelta": 3,
            "moraleDelta": 3,
            "summaryText": "军团在校场列阵操演，诸侯使者看完演武后客气了许多，贡金也按时送到了庄门。"
          }
        },
        {
          "id": "bribe_lords",
          "label": "私下馈礼，分化诸侯联盟",
          "hint": "花 45 金结交关键几家，不惊动旁人",
          "cost": {
            "gold": 45
          },
          "outcome": {
            "reputationDelta": 4,
            "orderDelta": 1,
            "summaryText": "几份厚礼送进了男爵与市长的书房，联名请愿书上的名字随后少了小半。"
          }
        }
      ]
    },
    "minStage": "regional_lord",
    "minTurn": 8
  },
  {
    "event": {
      "id": "evt_duke_feudal_council",
      "category": "diplomacy",
      "title": "大公领的诸侯会盟",
      "seasonTag": "会盟",
      "description": "你已晋位大公，麾下多座城镇与要塞的旗帜在会盟厅外猎猎作响。邻国使节与附庸诸侯齐聚一堂，有人求联姻，有人求封地，也有人冷眼旁观你的兵威。",
      "choices": [
        {
          "id": "host_feast",
          "label": "大摆会盟宴，厚待列国使节",
          "hint": "花 50 金、25 石粮与 2 颗宝石，换声望与遗物",
          "cost": {
            "gold": 50,
            "food": 25,
            "gems": 2
          },
          "outcome": {
            "resourceDelta": {
              "relics": 1
            },
            "reputationDelta": 8,
            "orderDelta": 3,
            "summaryText": "长桌从厅内摆到广场，列国使节在酒香中签下通好文书，临别还留下了一件贺礼。"
          }
        },
        {
          "id": "marriage_alliance",
          "label": "以联姻结盟，稳固侧翼",
          "hint": "花 35 金与 3 颗宝石置办聘礼，换长久声望",
          "cost": {
            "gold": 35,
            "gems": 3
          },
          "outcome": {
            "reputationDelta": 7,
            "moraleDelta": 2,
            "summaryText": "联姻的车队插着两国旗帜驶过边关，边境市集重新开张，盟友的旗帜也与你的并排升起。"
          }
        },
        {
          "id": "iron_hand",
          "label": "陈兵会盟厅外，以铁腕定座次",
          "hint": "需至少 120 兵力；诸侯会低头，名声要打折",
          "requiresMinArmySize": 120,
          "outcome": {
            "resourceDelta": {
              "gold": 30
            },
            "orderDelta": 3,
            "reputationDelta": -2,
            "summaryText": "重甲卫队列在阶下，诸侯们的争辩声低了下去，贡金与顺服一同摆上了案头。"
          }
        }
      ]
    },
    "minStage": "duke",
    "minTurn": 14
  },
  {
    "event": {
      "id": "evt_king_recognition",
      "category": "diplomacy",
      "title": "列强使节云集王宫",
      "seasonTag": "邦交",
      "description": "你已正式称王，王宫前的石阶落满各国使节的马车。北陆四强与南陆王国都派来了使者，要与你厘定国界、通商口岸与盟约文书。",
      "choices": [
        {
          "id": "grand_diplomacy",
          "label": "以国礼昭告列强，广结邦交",
          "hint": "花 60 金与 1 件遗物，换声望与宝石商货",
          "cost": {
            "gold": 60,
            "relics": 1
          },
          "outcome": {
            "resourceDelta": {
              "gems": 4
            },
            "reputationDelta": 10,
            "orderDelta": 3,
            "summaryText": "王宫钟声连鸣九响，列强使节在盟约上依次落印，新王国的名字被郑重写进诸国舆图。"
          }
        },
        {
          "id": "trade_pact",
          "label": "先签通商条约，以利相交",
          "hint": "出 2 颗宝石换 70 金与工具，先富起来",
          "cost": {
            "gems": 2
          },
          "outcome": {
            "resourceDelta": {
              "gold": 70,
              "tools": 2
            },
            "reputationDelta": 5,
            "summaryText": "关税文书签毕，第一批跨族商队当晚便驶入王都，金币与货物在市场上流转起来。"
          }
        },
        {
          "id": "closed_court",
          "label": "闭门自守，只收边境关税",
          "hint": "不花本钱，声望却有损",
          "outcome": {
            "resourceDelta": {
              "gold": 20
            },
            "orderDelta": 2,
            "reputationDelta": -2,
            "summaryText": "王宫只开了侧门迎客，列强使节悻悻而去，边境税卡倒是一分不少地收足了钱。"
          }
        }
      ]
    },
    "minStage": "king",
    "minTurn": 20
  },
  {
    "event": {
      "id": "evt_empire_governor_autonomy",
      "category": "empire",
      "title": "总督自治请愿",
      "seasonTag": "帝国·总督",
      "description": "帝国初立，边地诸区总督联名递上请愿书：要求明确自治权限、税赋分成与地方军团调遣之权。他们口称效忠，却也提醒帝国：广土之上，靠王都一纸诏令管不过来。",
      "choices": [
        {
          "id": "grant_autonomy",
          "label": "准予适度自治，换总督效忠",
          "hint": "花 40 金设官署，换秩序、声望与贡赋",
          "cost": {
            "gold": 40
          },
          "outcome": {
            "resourceDelta": {
              "gold": 25
            },
            "orderDelta": 3,
            "reputationDelta": 4,
            "summaryText": "总督们领了帝国印绶与自治宪章，边地税赋顺着新设的驿站源源不断送入帝库。"
          }
        },
        {
          "id": "centralize_imperial",
          "label": "中央集权，遣钦差查账",
          "hint": "花 25 金派钦差，把税权牢牢攥回枢密院",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "resourceDelta": {
              "gold": 40
            },
            "orderDelta": -1,
            "reputationDelta": 2,
            "summaryText": "钦差的马车碾过边地官道，几本藏了私账的册子被抄回帝都，地方上多了几分敬畏。"
          }
        },
        {
          "id": "compromise_charter",
          "label": "颁布折中宪章，划定权责",
          "hint": "花 30 金与 10 石粮，换取上下相安",
          "cost": {
            "gold": 30,
            "food": 10
          },
          "outcome": {
            "resourceDelta": {
              "tools": 2
            },
            "orderDelta": 4,
            "reputationDelta": 5,
            "summaryText": "总督与枢密院各退半步，盖章的新宪章贴遍边城，帝国的行政第一次真正落了地。"
          }
        }
      ]
    },
    "minTurn": 30,
    "requiresEmpire": true
  },
  {
    "event": {
      "id": "evt_empire_vassal_tribute",
      "category": "empire",
      "title": "臣属国的岁贡博弈",
      "seasonTag": "帝国·纳贡",
      "description": "臣属国的使团捧着礼盒入朝，却在岁贡数额上反复试探。有的请求以粮铁折抵金币，有的暗示减贡可以换取更稳固的忠诚——帝国要的是钱粮，还是听话的藩篱？",
      "choices": [
        {
          "id": "levy_full_tribute",
          "label": "严令如数纳贡，以充帝国府库",
          "hint": "需至少 100 兵力镇场；贡赋丰厚，属国心生怨言",
          "requiresMinArmySize": 100,
          "outcome": {
            "resourceDelta": {
              "gold": 60,
              "food": 20
            },
            "orderDelta": 1,
            "reputationDelta": -2,
            "summaryText": "帝国使者当庭宣读贡额，臣属国使团面色难看却不敢反驳，金币与粮车如数入库。"
          }
        },
        {
          "id": "reduce_tribute",
          "label": "减免岁贡，换取属国归心",
          "hint": "少收一笔钱，换来声望、秩序与宝石",
          "outcome": {
            "resourceDelta": {
              "gems": 2
            },
            "orderDelta": 2,
            "reputationDelta": 6,
            "summaryText": "减贡诏书一下，属国使团感激涕零，主动献上族中珍藏的宝石，边关也安稳了许多。"
          }
        },
        {
          "id": "barter_grain_iron",
          "label": "以粮易铁，各取所需",
          "hint": "出 20 石粮，换属国的金属与金币",
          "cost": {
            "food": 20
          },
          "outcome": {
            "resourceDelta": {
              "metal": 20,
              "gold": 25
            },
            "reputationDelta": 3,
            "summaryText": "帝国的粮车驶入属国，换回一车车寒铁与税金，双方都觉得这桩买卖做得体面。"
          }
        }
      ]
    },
    "minTurn": 30,
    "repeatable": true,
    "requiresEmpire": true
  },
  {
    "event": {
      "id": "evt_empire_privy_council",
      "category": "empire",
      "title": "帝国枢密院的派系之争",
      "seasonTag": "帝国·枢密",
      "description": "枢密院的长桌旁，军政两派为“继续东征”还是“先修内政”争得面红耳赤。财政大臣捧着账册沉默不语，所有人都在等皇帝陛下的一句定夺。",
      "choices": [
        {
          "id": "back_military_party",
          "label": "支持军政派，扩编帝国军团",
          "hint": "花 35 金与 2 批武器，换士气与军费收入",
          "cost": {
            "gold": 35,
            "weapons": 2
          },
          "outcome": {
            "resourceDelta": {
              "gold": 30
            },
            "orderDelta": 1,
            "moraleDelta": 3,
            "summaryText": "枢密院的军令印连夜发往各军团，军械库的炉火又旺了一截，将士们高呼帝国万岁。"
          }
        },
        {
          "id": "back_civil_party",
          "label": "支持民政派，劝课农桑",
          "hint": "花 30 金与 2 套工具，换粮食与民心",
          "cost": {
            "gold": 30,
            "tools": 2
          },
          "outcome": {
            "resourceDelta": {
              "food": 35
            },
            "orderDelta": 3,
            "reputationDelta": 3,
            "summaryText": "垦荒与水利的诏令颁行诸省，新翻的田垄一直铺到天际，帝国粮仓渐渐丰实。"
          }
        },
        {
          "id": "arbitrate_council",
          "label": "居中裁决，两派各领一半经费",
          "hint": "花 20 金设宴调和，换稳固朝局",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 3,
            "moraleDelta": 2,
            "summaryText": "皇帝在长桌两端各放下一杯酒，两派大臣碰杯言和，枢密院重新运转如常。"
          }
        }
      ]
    },
    "minTurn": 30,
    "repeatable": true,
    "requiresEmpire": true
  },
  {
    "event": {
      "id": "evt_empire_legion_triumph",
      "category": "empire",
      "title": "帝国军团的凯旋式",
      "seasonTag": "帝国·凯旋",
      "description": "帝国军团得胜归来，铁甲与战旗从城门一直铺到广场，俘获的军旗在三军阵前猎猎作响。军团长请旨：这场凯旋该如何犒赏，才能既振军威、又不伤民力？",
      "choices": [
        {
          "id": "grand_triumph",
          "label": "举行盛大凯旋式，与民同庆",
          "hint": "花 45 金与 20 石粮，换声望、士气与武器",
          "cost": {
            "gold": 45,
            "food": 20
          },
          "outcome": {
            "resourceDelta": {
              "weapons": 2
            },
            "orderDelta": 2,
            "moraleDelta": 5,
            "reputationDelta": 7,
            "summaryText": "凯旋门下花雨纷飞，军团踏着整齐步伐走过广场，帝国的威名顺着商道传遍四方。"
          }
        },
        {
          "id": "reward_veterans",
          "label": "厚赏老兵，抚恤阵亡者家属",
          "hint": "花 35 金，换军心与工匠手艺",
          "cost": {
            "gold": 35
          },
          "outcome": {
            "resourceDelta": {
              "tools": 2
            },
            "orderDelta": 2,
            "moraleDelta": 4,
            "summaryText": "阵亡者名册被郑重刻上纪念碑，老兵们领到赏金与酒肉，军营里传唱着帝国的军歌。"
          }
        },
        {
          "id": "settle_legion",
          "label": "解甲归田，屯垦帝国边地",
          "hint": "花 20 金安置，换粮食与人口增长",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "food": 25
            },
            "civiliansDelta": 6,
            "orderDelta": 3,
            "summaryText": "卸下铁甲的老兵在边地立起新村，犁铧翻开黑土，帝国的疆域多了几缕炊烟。"
          }
        }
      ]
    },
    "minTurn": 30,
    "repeatable": true,
    "requiresEmpire": true
  },
  {
    "event": {
      "id": "evt_empire_hegemony_omen",
      "category": "empire",
      "title": "世界霸权的危机征兆",
      "seasonTag": "帝国·霸权",
      "description": "帝国霸业如日中天，异象却接连而至：北陆列强的密使频繁往来，南陆猩红裂谷的红雾再度翻涌，星象师则称旧秩序的守护者正在暗中结盟。史官知道，这是霸权前夜最后的考验。",
      "choices": [
        {
          "id": "claim_hegemony",
          "label": "以帝国之威昭告天下，正位霸权",
          "hint": "花 60 金与 2 件遗物，换声望、士气与金库",
          "cost": {
            "gold": 60,
            "relics": 2
          },
          "outcome": {
            "resourceDelta": {
              "gold": 50
            },
            "orderDelta": 2,
            "moraleDelta": 4,
            "reputationDelta": 10,
            "summaryText": "帝国使节捧着古代遗物出使列国，旧秩序的盟约在铁与火面前松动，霸权之旗高高升起。"
          }
        },
        {
          "id": "crush_old_order",
          "label": "先发制人，清剿旧秩序密探",
          "hint": "需至少 200 兵力；以军威扫平暗流",
          "requiresMinArmySize": 200,
          "outcome": {
            "resourceDelta": {
              "weapons": 3
            },
            "orderDelta": 3,
            "moraleDelta": 3,
            "reputationDelta": 4,
            "summaryText": "帝国军团连夜拔除数处密探据点，缴获的军械堆满广场，列强使节的态度骤然恭顺。"
          }
        },
        {
          "id": "offer_peace_cup",
          "label": "以金帛与宝石换取暂时安宁",
          "hint": "花 45 金与 3 颗宝石，稳住列强再图后计",
          "cost": {
            "gold": 45,
            "gems": 3
          },
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 6,
            "summaryText": "和平的酒杯在列强使馆间传递，边境的烽火暂时熄了，帝国赢得了整军经武的宝贵时日。"
          }
        }
      ]
    },
    "minTurn": 35,
    "requiresEmpire": true
  }
]

const HIDDEN_EVENT_LIBRARY: Array = [
  # ── 暗线 A：裂戒余烬（所罗门家族 · 弗利茨帝党 · 铁血十字会） ───────────────
  {
    "event": {
      "id": "hid_split_ring_whisper",
      "category": "politics",
      "title": "裂戒低语",
      "seasonTag": "旧闻",
      "description": "深夜校对名册时，烛火照出两枚几乎相同的裂戒印痕——一端刻着所罗门古军阵纹，另一端沾着弗利茨旧帝党的火漆残屑。随从低声禀报，近来有戴无徽兜帽的人在庄外酒馆打听这枚半戒的去向。",
      "choices": [
        {
          "id": "ring_investigate",
          "label": "暗中查访半戒源头",
          "hint": "花 20 金买通酒馆眼线，顺藤摸清旧约残卷",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "relics": 1
            },
            "reputationDelta": 3,
            "storyFlag": "flag:ring_investigated",
            "summaryText": "眼线从旧驿站墙缝里摸出一卷烧剩半页的所罗门兵符，随卷还压着一枚古旧印戒。"
          }
        },
        {
          "id": "ring_hunt_cross",
          "label": "派卫队伏击盯梢者",
          "hint": "需至少 30 兵力；擒下铁血十字会的耳目",
          "requiresMinArmySize": 30,
          "outcome": {
            "resourceDelta": {
              "weapons": 2,
              "gold": 15
            },
            "moraleDelta": 2,
            "reputationDelta": 2,
            "storyFlag": "flag:ring_hunted",
            "summaryText": "夜哨在林道截住三名黑袍人，搜出的铁制十字徽章与弗利茨制式短铳令人心惊。"
          }
        },
        {
          "id": "ring_sell_rumor",
          "label": "装作不知，任消息流向黑市",
          "hint": "不担干系，顺便收一笔封口费",
          "outcome": {
            "resourceDelta": {
              "gold": 25
            },
            "reputationDelta": -2,
            "storyFlag": "flag:ring_sold",
            "summaryText": "消息在黑市转了几手便沉入水底，酒馆掌柜悄悄送来一袋无名金币。"
          }
        }
      ]
    },
    "minTurn": 10,
    "anyConditionGroup": [
      { "requiresAnyRosterId": ["tavern_general_walter", "tavern_general_orlando", "evt_char_cedric_greyrose"] },
      { "requiresSeenAny": ["flag:cedric_sheltered"] }
    ]
  },
  {
    "event": {
      "id": "hid_iron_cross_foundry",
      "category": "military",
      "title": "无名炉膛",
      "seasonTag": "秘档",
      "description": "矿工与铁匠在旧渣堆下掘出一座被封死的无名炉膛，炉壁铸着铁血十字会的倒刺徽记，里头仍堆着未及运走的抑魔黑铁锭与一箱刻有圣加兰编号的枪管。",
      "choices": [
        {
          "id": "foundry_seal",
          "label": "拆毁邪徽、净化炉膛重铸",
          "hint": "花 25 金请匠师拆解改铸，不留邪祀痕迹",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "resourceDelta": {
              "metal": 14,
              "weapons": 4
            },
            "orderDelta": 2,
            "reputationDelta": 3,
            "storyFlag": "flag:foundry_sealed",
            "summaryText": "邪徽被铁锤敲碎回炉，重铸出的黑铁锭与枪管干净利落地入了领地军械库。"
          }
        },
        {
          "id": "foundry_reclaim",
          "label": "保留炉膛秘法，秘密量产",
          "hint": "出 10 金属试炉，换更多抑魔武器与工具",
          "cost": {
            "metal": 10
          },
          "outcome": {
            "resourceDelta": {
              "weapons": 7,
              "tools": 3
            },
            "moraleDelta": 2,
            "reputationDelta": -1,
            "storyFlag": "flag:foundry_reclaimed",
            "summaryText": "炉火在夜半重燃，出炉的枪管泛着冷青微光，只是老匠师再不肯让学徒靠近炉底。"
          }
        },
        {
          "id": "foundry_pact",
          "label": "封存现场，上报旧账留档",
          "hint": "不动炉膛，稳妥收拢散落铁料",
          "outcome": {
            "resourceDelta": {
              "metal": 8
            },
            "orderDelta": 1,
            "storyFlag": "flag:foundry_pact",
            "summaryText": "石板重新压住无名炉膛，散落外头的铁料收归官库，一切仿佛从未被惊动。"
          }
        }
      ]
    },
    "minTurn": 16,
    "requiresSeenAll": ["hid_split_ring_whisper"],
    "requiresAnyBuilding": ["forge", "iron_mine"]
  },
  {
    "event": {
      "id": "hid_solomon_oath",
      "category": "diplomacy",
      "title": "十二戒残章",
      "seasonTag": "旧约",
      "description": "月蚀之夜，一位肩披旧帝国残旗的独臂骑士叩响内庭石门。他捧来圣加兰十二契约戒的最后几页军阵残章，只问你愿否接过所罗门氏散落四方的旧誓——或干脆将这段不合时宜的旧史付之一炬。",
      "choices": [
        {
          "id": "solomon_reforge",
          "label": "重铸守戒之誓，迎残旗入列",
          "hint": "花 50 金置办军仪，招揽旧帝国守戒名将洛兰·断钥",
          "cost": {
            "gold": 50
          },
          "outcome": {
            "grantCharacter": {
              "id": "hid_char_loran_brokenkey",
              "name": "洛兰·断钥",
              "title": "十二戒守夜人",
              "race": "human",
              "role": "general",
              "command": 8,
              "stewardship": 8,
              "diplomacy": 7,
              "upkeepGold": 13,
              "hireCostGold": 160,
              "injuredMonthsLeft": 0,
              "bio": "守卫圣加兰十二契约戒军阵残章的最后传人，曾见证弗利茨帝党覆灭。他将断损的锁钥挂在剑柄之上，誓言只效忠能守住新秩序而不堕入邪祭的领主。",
              "trait": "守戒旧律：治军严明兼通内政，最擅以重步与枪阵破邪"
            },
            "resourceDelta": {
              "relics": 1
            },
            "reputationDelta": 6,
            "moraleDelta": 4,
            "storyFlag": "flag:chain_ring_true",
            "summaryText": "独臂骑士单膝跪地，将残章与断钥呈上案头，军营夜半的鼓点从此多了一分古意。"
          }
        },
        {
          "id": "solomon_burn",
          "label": "当众焚毁残章，斩断旧约纠葛",
          "hint": "立威定心，不教过往幽魂羁绊黑铁新邦",
          "outcome": {
            "orderDelta": 3,
            "moraleDelta": 2,
            "reputationDelta": 2,
            "storyFlag": "flag:chain_ring_burned",
            "summaryText": "残章在铜盆里化作灰烬，骑士沉默良久，行礼后消失在黎明前的薄雾中。"
          }
        },
        {
          "id": "solomon_trade",
          "label": "录抄副本后，将原件转卖藏家",
          "hint": "不留包袱，换回一笔厚金",
          "outcome": {
            "resourceDelta": {
              "gold": 65
            },
            "reputationDelta": -3,
            "storyFlag": "flag:chain_ring_sold",
            "summaryText": "匿名藏家的马车在夜色里悄悄驶离，留下的金箱沉得压弯了车轴。"
          }
        }
      ]
    },
    "minTurn": 24,
    "requiresSeenAll": ["hid_iron_cross_foundry"],
    "anyConditionGroup": [
      { "minStage": "regional_lord" },
      { "requiresMinRelics": 2 }
    ]
  },

  # ── 暗线 B：倒悬五指与黄昏守夜（拜血教 · 魔女家族 · 黄昏修道院） ───────────
  {
    "event": {
      "id": "hid_witch_needle_letter",
      "category": "politics",
      "title": "银针密笺",
      "seasonTag": "暗流",
      "description": "一封用苦艾墨水书写的密笺夹在药草筐底送到书房，落款是魔女家族的银针暗徽：她们愿与你交换几份古艾格斯秘方与南陆情报，前提是你对某批经由领地暗道南下的“货物”睁一只眼闭一只眼。",
      "choices": [
        {
          "id": "witch_report_dusk",
          "label": "将密笺封送黄昏修道院",
          "hint": "花 15 金遣使密报，赢取修道院与正统势力敬重",
          "cost": {
            "gold": 15
          },
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 5,
            "storyFlag": "flag:witch_betrayed",
            "summaryText": "修道院的灰袍使者连夜取走密笺，临别留下一枚刻着净世钟徽的银符。"
          }
        },
        {
          "id": "witch_limited_deal",
          "label": "仅换取草药秘方，严禁血祭过境",
          "hint": "出 4 捆草药试药，走钢丝般换取炼金收益",
          "cost": {
            "herbs": 4
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 4,
              "gold": 25
            },
            "orderDelta": -1,
            "storyFlag": "flag:witch_deal",
            "summaryText": "信使在暗巷换走药材，留下几瓶莹绿萃取液与一句“别问太多”的忠告。"
          }
        },
        {
          "id": "witch_dark_pact",
          "label": "暗允暗桩借道，收下禁术重利",
          "hint": "获重金与魔材，但黄昏修道院的骑士长绝不会容忍此事",
          "outcome": {
            "resourceDelta": {
              "gold": 60,
              "magicMaterials": 6
            },
            "orderDelta": -3,
            "reputationDelta": -6,
            "removeCharacterId": "tavern_general_sebastian",
            "storyFlag": "flag:dark_pact",
            "summaryText": "暗门在子夜悄然开启，成箱金锭与魔材抬入地窖，领地里的低语却一夜多了起来。"
          }
        }
      ]
    },
    "minTurn": 12,
    "requiresSeenAny": ["evt_blood_cult", "evt_assassination_plot"],
    "anyConditionGroup": [
      { "requiresMinHerbs": 4 },
      { "requiresAnyBuilding": ["alchemy_lab", "tavern"] }
    ]
  },
  {
    "event": {
      "id": "hid_dusk_vigil_trial",
      "category": "politics",
      "title": "灰袍夜审",
      "seasonTag": "审讯",
      "description": "黄昏修道院的巡察使连夜抵临，在庄园偏厅摆开灰布圣徽：他们追查的倒悬五指邪教据点已迁入你辖境边缘，要求领地交出全部涉案密探名录，并协防即将到来的清剿。",
      "choices": [
        {
          "id": "dusk_ally_purge",
          "label": "倾力协防，公开清查领内暗桩",
          "hint": "花 30 金配合审讯，换声望与治安大涨",
          "cost": {
            "gold": 30
          },
          "outcome": {
            "orderDelta": 4,
            "reputationDelta": 5,
            "moraleDelta": 2,
            "storyFlag": "flag:dusk_allied",
            "summaryText": "灰袍客与领地卫队彻夜巡查，几处伪装成粮仓的暗点被一举拔除。"
          }
        },
        {
          "id": "dusk_keep_sovereignty",
          "label": "婉拒越权审讯，由领地法司自查",
          "hint": "不交出治权，稳住诸侯体面",
          "outcome": {
            "orderDelta": 2,
            "reputationDelta": 2,
            "storyFlag": "flag:dusk_secular",
            "summaryText": "巡察使冷着脸收起圣徽，只留下一份嫌疑名单便策马离去。"
          }
        },
        {
          "id": "dusk_seize_records",
          "label": "扣留巡察卷宗，反手清洗异己",
          "hint": "借机攫取财货，名声将蒙上阴影",
          "outcome": {
            "resourceDelta": {
              "gold": 35
            },
            "orderDelta": -2,
            "reputationDelta": -4,
            "storyFlag": "flag:dusk_seized",
            "summaryText": "几箱审讯卷宗被锁进领主书房，抄没的资财入库，修道院从此不再遣使。"
          }
        }
      ]
    },
    "minTurn": 18,
    "requiresSeenAll": ["hid_witch_needle_letter"],
    "anyConditionGroup": [
      { "requiresSeenAny": ["evt_dusk_monastery"] },
      { "requiresAnyRosterId": ["tavern_priest_scarlet", "tavern_general_sebastian"] }
    ]
  },
  {
    "event": {
      "id": "hid_five_fingers_eclipse",
      "category": "world",
      "title": "五指蚀月",
      "seasonTag": "邪祟",
      "description": "旧矿道深处的倒悬五指祭坛终究被点亮，猩红雾气顺着井口向上翻涌。拜血教祭司试图以古艾格斯血祭唤醒地底沉眠的残响，而一名自称夜针的魔女使者却悄然现身，声称能替你反夺这座阵眼。",
      "choices": [
        {
          "id": "eclipse_iron_purge",
          "label": "挥师强攻，铁血踏平血祭坛",
          "hint": "需至少 110 兵力；以三军炮火彻底埋葬邪祀",
          "requiresMinArmySize": 110,
          "outcome": {
            "resourceDelta": {
              "relics": 2,
              "gold": 30
            },
            "orderDelta": 5,
            "moraleDelta": 4,
            "reputationDelta": 8,
            "storyFlag": "flag:chain_cult_purged",
            "summaryText": "黑铁步枪齐射撕裂了红雾，祭坛在轰鸣中坍塌，遗骸里掘出两件古旧圣物。"
          }
        },
        {
          "id": "eclipse_witch_invert",
          "label": "借魔女秘药逆转阵纹，收编夜针",
          "hint": "花 40 金与 10 捆草药，获隐秘内政奇才薇拉·夜针",
          "cost": {
            "gold": 40,
            "herbs": 10
          },
          "outcome": {
            "grantCharacter": {
              "id": "hid_char_vera_nightneedle",
              "name": "薇拉·夜针",
              "title": "逆纹魔女执事",
              "race": "human",
              "role": "steward",
              "command": 3,
              "stewardship": 9,
              "diplomacy": 8,
              "upkeepGold": 11,
              "hireCostGold": 150,
              "injuredMonthsLeft": 0,
              "bio": "脱离拜血教疯狂血祭的魔女家族旁支学者，精通古艾格斯药理与暗网账目。她随身只带三枚银针与半册禁药方，替领主理顺财税的同时，也替领地挡住地下暗流。",
              "trait": "夜针密算：精于财政与暗线情报，能化地下黑市为税源"
            },
            "resourceDelta": {
              "magicMaterials": 6
            },
            "orderDelta": 1,
            "reputationDelta": -2,
            "storyFlag": "flag:chain_cult_witch",
            "summaryText": "苦艾与银针落入阵眼，红雾倒卷熄灭；薇拉收起药囊，平静地向你行了一礼。"
          }
        },
        {
          "id": "eclipse_seal_tunnel",
          "label": "炸塌井道，将祭坛永封地底",
          "hint": "不冒奇险，护住领民安稳",
          "outcome": {
            "orderDelta": 3,
            "reputationDelta": 3,
            "storyFlag": "flag:chain_cult_sealed",
            "summaryText": "巨石与泥浆封死了整条旧井，红雾渐渐散去，只是夜里偶有风声从岩缝传出。"
          }
        }
      ]
    },
    "minTurn": 26,
    "requiresSeenAll": ["hid_dusk_vigil_trial"],
    "anyConditionGroup": [
      { "minStage": "duke" },
      { "requiresAnyBuilding": ["arcane_spire", "royal_palace"] }
    ]
  },

  # ── 暗线 C：渡鸦档案与黑铁真相（隐秘贤者 · 古加兰 · 抑魔矿石） ─────────────
  {
    "event": {
      "id": "hid_raven_rubbing",
      "category": "world",
      "title": "渡鸦衔来的拓片",
      "seasonTag": "遗刻",
      "description": "一只脚环刻着加兰数字的灰羽渡鸦连续三夜停在主楼窗台，留下一卷用炭粉拓下的地底碑文：上面并列刻着圣加兰王徽、古加兰镇钉，以及今日铁矿脉深处常见的结晶纹路。",
      "choices": [
        {
          "id": "raven_verify",
          "label": "拨款请隐秘学者逐字译校",
          "hint": "花 20 金核对碑文，换魔材与声望",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 4
            },
            "reputationDelta": 3,
            "storyFlag": "flag:sage_verified",
            "summaryText": "学者译出碑角一行小字：“凡以黑铁镇魔者，须记铁下仍有门。”"
          }
        },
        {
          "id": "raven_invite",
          "label": "沿渡鸦来路邀隐秘贤者入席",
          "hint": "出 1 份魔材作信物，换遗物与知识线索",
          "cost": {
            "magicMaterials": 1
          },
          "outcome": {
            "resourceDelta": {
              "relics": 1
            },
            "reputationDelta": 2,
            "storyFlag": "flag:sage_invited",
            "summaryText": "三日后驿站多了一口无名木箱，里头放着一件圣加兰测绘仪与半卷矿脉图。"
          }
        },
        {
          "id": "raven_suppress",
          "label": "焚毁拓片，禁谈地底异闻",
          "hint": "免得矿工惶恐，保住井下秩序",
          "outcome": {
            "orderDelta": 2,
            "storyFlag": "flag:sage_suppressed",
            "summaryText": "拓片化作飞灰，矿场照常敲响晨钟，领民不再议论岩层里的怪字。"
          }
        }
      ]
    },
    "minTurn": 11,
    "anyConditionGroup": [
      { "requiresAnyExploredRuin": true },
      { "requiresMinRelics": 2 },
      { "requiresAnyRosterId": ["tavern_steward_elena"] }
    ]
  },
  {
    "event": {
      "id": "hid_black_iron_echo",
      "category": "economy",
      "title": "黑铁的回声",
      "seasonTag": "秘矿",
      "description": "锻造炉火达到峰值那夜，高塔魔晶仪与铁矿井同时发出低沉共鸣。学者们终于确证了一个被列强刻意掩盖的事实：所谓“抑魔黑铁”，原是圣加兰黄昏时镇压古艾格斯裂隙的封印余烬——每多采一锭黑铁，地底的锁扣便松动一分。",
      "choices": [
        {
          "id": "iron_balance",
          "label": "依古法留柱停采，改炼节制之铁",
          "hint": "花 30 金与 8 金属加固矿柱，稳住地脉",
          "cost": {
            "gold": 30,
            "metal": 8
          },
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 6,
              "tools": 2
            },
            "orderDelta": 3,
            "reputationDelta": 4,
            "storyFlag": "flag:iron_balanced",
            "summaryText": "匠师按古图保留了十二根镇脉铁柱，炉火收敛而醇厚，高塔杂音骤减。"
          }
        },
        {
          "id": "iron_supremacy",
          "label": "无视旧戒，全速开炉铸兵",
          "hint": "地脉代价留给后人，眼前只要黑铁与军械",
          "outcome": {
            "resourceDelta": {
              "metal": 16,
              "weapons": 6
            },
            "moraleDelta": 2,
            "reputationDelta": -2,
            "storyFlag": "flag:iron_supremacy",
            "summaryText": "鼓风炉昼夜轰鸣，成批黑铁与武器堆满库房，只是矿井深处的风声愈发潮湿。"
          }
        },
        {
          "id": "iron_archive",
          "label": "密录成册，暂锁入书房暗匣",
          "hint": "秘而不宣，留待日后决断",
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 3
            },
            "orderDelta": 1,
            "storyFlag": "flag:iron_archived",
            "summaryText": "测绘记录被锁进铜匣，唯有领主与少数亲信知晓炉火背后的分量。"
          }
        }
      ]
    },
    "minTurn": 19,
    "requiresSeenAll": ["hid_raven_rubbing"],
    "requiresAllBuildingGroups": [
      ["forge", "iron_mine"],
      ["arcane_spire", "alchemy_lab"]
    ]
  },
  {
    "event": {
      "id": "hid_hidden_archive_key",
      "category": "world",
      "title": "灰袍的托付",
      "seasonTag": "秘档",
      "description": "隐秘贤者议会的密使深夜现身，将一枚刻着无名星图的银钥放在案头：圣加兰黄昏的真正记录、十二契约戒的去向与黑铁地脉的阈值图谱皆封存于此，他们愿视你的取舍而定去留。",
      "choices": [
        {
          "id": "archive_reveal",
          "label": "立约守护真相，与贤者共修新纪史册",
          "hint": "花 40 金设秘阁藏卷，换遗物、魔材与大贤者敬重",
          "cost": {
            "gold": 40
          },
          "outcome": {
            "resourceDelta": {
              "relics": 1,
              "magicMaterials": 8
            },
            "reputationDelta": 7,
            "orderDelta": 2,
            "storyFlag": "flag:chain_sage_revealed",
            "summaryText": "密阁灯火通宵未熄，第四纪元之前的断代终于接上，渡鸦衔着新令飞向诸城。"
          }
        },
        {
          "id": "archive_guard",
          "label": "封存银钥，仅作危机备忘",
          "hint": "收下银钥与少量资材，不公开震动天下",
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 4,
              "gold": 25
            },
            "orderDelta": 2,
            "reputationDelta": 3,
            "storyFlag": "flag:chain_sage_guarded",
            "summaryText": "银钥沉入领主印匣底层，贤者密使点头离去，留下一句“望君慎用”。"
          }
        },
        {
          "id": "archive_forged",
          "label": "熔毁旧钥，宣布黑铁时代唯人定胜天",
          "hint": "绝不向旧纪元幽灵低头，以军工与秩序立国",
          "outcome": {
            "resourceDelta": {
              "weapons": 4,
              "tools": 3
            },
            "moraleDelta": 3,
            "reputationDelta": 1,
            "storyFlag": "flag:chain_sage_forged",
            "summaryText": "银钥在锻炉中化为一缕青烟，工匠与士兵欢呼雀跃，密使则再未出现。"
          }
        }
      ]
    },
    "minTurn": 28,
    "requiresSeenAll": ["hid_black_iron_echo"],
    "anyConditionGroup": [
      { "requiresMinRelics": 3 },
      { "minStage": "duke" }
    ]
  },

  # ── 暗线 D：云端灰约与猩红裂谷（霜迁古史 · 龙族利维希德 · 裂谷真相） ──────
  {
    "event": {
      "id": "hid_frost_migration_stele",
      "category": "world",
      "title": "霜迁古碑",
      "seasonTag": "古史",
      "description": "商队与测绘卒在旧界道旁扶起一座半埋的寒铁界碑，上面以巨人卢恩与亡灵古字并刻着「霜迁与灰约」：长冬血战后，巨人王庭南迁高地、人类商帮接管凯里亚旧港、诺瑟理亡灵北徙地峡——皆是为了绕开云端与裂谷划下的禁线。",
      "choices": [
        {
          "id": "stele_honor",
          "label": "重立界碑，传抄南北迁徙古史",
          "hint": "花 20 金修缮古碑，换诸族敬意与治安",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "reputationDelta": 5,
            "orderDelta": 2,
            "storyFlag": "flag:stele_honored",
            "summaryText": "苔藓被洗净后，过往的巨人佣兵与人类商旅都在碑前驻足片刻，行了一个古老的抚胸礼。"
          }
        },
        {
          "id": "stele_map",
          "label": "按碑背古道重绘商路图",
          "hint": "出 1 套工具拓印，换宝石与金币商利",
          "cost": {
            "tools": 1
          },
          "outcome": {
            "resourceDelta": {
              "gems": 3,
              "gold": 25
            },
            "reputationDelta": 2,
            "storyFlag": "flag:stele_mapped",
            "summaryText": "碑背藏着三条避开沼泽与暗礁的古商道，商会很快据此开辟了新货线。"
          }
        },
        {
          "id": "stele_raze",
          "label": "推倒旧碑，熔铁改铸界桩",
          "hint": "不认陈年旧界，落袋几锭寒铁",
          "outcome": {
            "resourceDelta": {
              "metal": 10
            },
            "reputationDelta": -2,
            "storyFlag": "flag:stele_razed",
            "summaryText": "界碑被绳索拉倒拖回工坊，化作了十锭成色上佳的寒铁。"
          }
        }
      ]
    },
    "minTurn": 14,
    "anyConditionGroup": [
      { "requiresMinOwnedHexes": 6 },
      { "minStage": "regional_lord" },
      { "requiresAnyRace": ["giant", "undead", "elf"] },
      { "requiresAnyRosterId": ["tavern_engineer_borin", "tavern_priest_oswin"] }
    ]
  },
  {
    "event": {
      "id": "hid_crimson_rift_fog",
      "category": "world",
      "title": "裂谷红雾北飘",
      "seasonTag": "异象",
      "description": "南风连吹七日，天际隐约泛起一层铁锈般的猩红薄雾——那是南大陆猩红裂谷千年一度的潮汐异动。药师警告红雾伤肺蚀魂，边军却发现雾中竟裹着古艾格斯时期的魔能尘埃。",
      "choices": [
        {
          "id": "rift_ward",
          "label": "熬制苦艾汤剂并设结界护民",
          "hint": "花 25 金与 8 捆草药，护住领地治安与军心",
          "cost": {
            "gold": 25,
            "herbs": 8
          },
          "outcome": {
            "orderDelta": 4,
            "moraleDelta": 3,
            "reputationDelta": 4,
            "storyFlag": "flag:rift_warded",
            "summaryText": "苦艾烟柱在各村升起，法师塔的微光把红雾挡在城墙之外，领民安然无恙。"
          }
        },
        {
          "id": "rift_harvest",
          "label": "趁雾收集结晶尘埃，封关自守",
          "hint": "无须破费，换魔材却苦了边境商旅",
          "outcome": {
            "resourceDelta": {
              "magicMaterials": 6
            },
            "orderDelta": -1,
            "storyFlag": "flag:rift_blockaded",
            "summaryText": "高塔收集器凝出几罐赤蓝杂晶，关卡紧闭半月后，红雾终于随北风退去。"
          }
        },
        {
          "id": "rift_shelter",
          "label": "开仓接纳南来避雾流民",
          "hint": "出 15 石粮赈济，换人口与声望",
          "cost": {
            "food": 15
          },
          "outcome": {
            "civiliansDelta": 8,
            "reputationDelta": 5,
            "orderDelta": 1,
            "storyFlag": "flag:rift_sheltered",
            "summaryText": "南来的商旅与流民在庄园外搭起棚屋，领地多了八户熟稔南陆风土的人家。"
          }
        }
      ]
    },
    "minTurn": 25,
    "anyConditionGroup": [
      { "minStage": "king" },
      { "requiresAnyZoneOwned": ["south_continent", "central_isthmus"] },
      { "requiresSeenAny": ["hid_iron_cross_foundry", "hid_dusk_vigil_trial", "hid_black_iron_echo"] }
    ]
  },
  {
    "event": {
      "id": "hid_livihid_envoy",
      "category": "empire",
      "title": "利维希德的云端使节",
      "seasonTag": "云使",
      "description": "苍穹骤暗，一头翼展如城墙的银鳞巨龙掠过王都钟楼，却未降下吐息，只在广场石阶放下一位披星图长袍的龙裔使节。对方带来天空之城利维希德的口谕：白银灰约已近百年未曾重续，云端正观望黑铁新主将把世界带向何处。",
      "choices": [
        {
          "id": "dragon_covenant",
          "label": "以古代遗物为聘，重续白银灰约",
          "hint": "献 2 件遗物与 50 金，换龙族观礼与天下威望",
          "cost": {
            "relics": 2,
            "gold": 50
          },
          "outcome": {
            "resourceDelta": {
              "gems": 6,
              "magicMaterials": 8
            },
            "reputationDelta": 12,
            "moraleDelta": 5,
            "storyFlag": "flag:chain_dragon_covenant",
            "summaryText": "龙裔使节收下遗物，在帝国舆图上落下银印；巨龙振翼穿云而去，列强使馆彻夜灯明。"
          }
        },
        {
          "id": "dragon_iron_reply",
          "label": "以黑铁礼炮相送，宣告地上秩序由地上定",
          "hint": "不向云端低头，军心大振却震动四方",
          "outcome": {
            "moraleDelta": 6,
            "orderDelta": 2,
            "reputationDelta": 4,
            "storyFlag": "flag:chain_dragon_iron",
            "summaryText": "三排黑铁重炮齐鸣致礼，使节冷笑收回银卷，巨龙在云层深处留下一声低沉龙吟。"
          }
        },
        {
          "id": "dragon_ask_truth",
          "label": "设茶礼问询圣加兰黄昏与裂谷旧事",
          "hint": "以礼相待，换一段珍贵的云端密录",
          "outcome": {
            "resourceDelta": {
              "relics": 1
            },
            "reputationDelta": 6,
            "orderDelta": 2,
            "storyFlag": "flag:chain_dragon_truth",
            "summaryText": "使节叹息一声，道出圣加兰当年封谷之战的半段真相，并留下一枚龙鳞刻符。"
          }
        }
      ]
    },
    "minTurn": 34,
    "requiresSeenAll": ["hid_crimson_rift_fog"],
    "anyConditionGroup": [
      { "requiresEmpire": true },
      { "minStage": "king", "requiresMinRelics": 4 }
    ]
  }
]


static func get_tavern_character_pool() -> Array:
	return TAVERN_CHARACTER_POOL.duplicate(true)


static func get_event_library() -> Array:
	return EVENT_LIBRARY.duplicate(true)


static func get_hidden_event_library() -> Array:
	return HIDDEN_EVENT_LIBRARY.duplicate(true)


const EASTER_EGG_EVENT_LIBRARY: Array = [
  {
    "event": {
      "id": "egg_apxs_apxia_starlight",
      "category": "world",
      "title": "初火铸者与白发红瞳的少女",
      "seasonTag": "秘客",
      "description": "暮色中一辆悬着黑铁星徽的马车停在领主府阶前。沉静的初火铸世匠师 APXS 携爱女阿普希娅步下车阶——少女一头如初雪般垂落的大波浪白发随晚风轻扬，一双似焰般清亮的赤瞳好奇地打量着城垛与炉火。APXS 递上刻着最初历法的黑铁铜板，笑言世界炉火已燃，往后史册归你执笔，只望让女儿阿普希娅留在此处赏一赏人间烟火。",
      "choices": [
        {
          "id": "welcome_apxia_feast",
          "label": "设星火宾礼相迎，邀阿普希娅入幕",
          "hint": "花 20 金设宴接风，得阿普希娅效忠（初火灯影：治安+2、人口增长+15%、全军月复士气+3）",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_apxia",
              "name": "阿普希娅",
              "title": "初火白发赤瞳少女",
              "race": "human",
              "role": "steward",
              "command": 8,
              "stewardship": 10,
              "diplomacy": 10,
              "upkeepGold": 8,
              "hireCostGold": 110,
              "injuredMonthsLeft": 0,
              "bio": "初火铸世匠师 APXS 之女，有着如初雪般垂落的大波浪白发与红宝石般灵动的赤瞳，颈间常佩父亲赠予的黑铁星徽。她好奇而温柔地穿行于领地街巷与炉火之间，所至之处民心安泰。",
              "trait": "初火灯影：在册时全领治安+2、人口增长+15%、全军月复士气+3"
            },
            "resourceDelta": {
              "relics": 1
            },
            "moraleDelta": 4,
            "storyFlag": "flag:egg_apxia",
            "summaryText": "星火灯盏在主厅点亮，白发赤瞳的少女提着裙摆行了一礼，APXS 则留下一块初火历法铜板悄然远行。"
          }
        },
        {
          "id": "welcome_apxia_tea",
          "label": "炉火茶叙挽留，请阿普希娅常驻内庭",
          "hint": "不费金库，邀阿普希娅入幕效忠（初火灯影：治安+2、人口增长+15%、全军月复士气+3）",
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_apxia",
              "name": "阿普希娅",
              "title": "初火白发赤瞳少女",
              "race": "human",
              "role": "steward",
              "command": 8,
              "stewardship": 10,
              "diplomacy": 10,
              "upkeepGold": 8,
              "hireCostGold": 110,
              "injuredMonthsLeft": 0,
              "bio": "初火铸世匠师 APXS 之女，有着如初雪般垂落的大波浪白发与红宝石般灵动的赤瞳，颈间常佩父亲赠予的黑铁星徽。她好奇而温柔地穿行于领地街巷与炉火之间，所至之处民心安泰。",
              "trait": "初火灯影：在册时全领治安+2、人口增长+15%、全军月复士气+3"
            },
            "orderDelta": 2,
            "storyFlag": "flag:egg_apxia",
            "summaryText": "炉火边几盏清茶叙罢，APXS 微笑挥别，阿普希娅则兴致勃勃地接过了内庭的星徽钥匙。"
          }
        },
        {
          "id": "accept_apxs_tablet",
          "label": "收下初火历法铜板，目送父女继续游历",
          "hint": "婉拒留驻，获金币、遗物与声望",
          "outcome": {
            "resourceDelta": {
              "gold": 35,
              "relics": 1
            },
            "reputationDelta": 4,
            "storyFlag": "flag:egg_apxs_met",
            "summaryText": "黑铁星徽马车渐行渐远，阿普希娅从车窗探出大波浪白发朝城垛挥了挥手，案头留下温热的初火铜板。"
          }
        }
      ]
    },
    "nameTriggers": ["apxs", "阿普希娅", "阿普"],
    "naturalConditions": {
      "minTurn": 7,
      "anyConditionGroup": [
        { "requiresAnyBuilding": ["tavern", "council_hall"] },
        { "requiresMinOwnedHexes": 4 },
        { "requiresMinRelics": 1 }
      ]
    }
  },
  {
    "event": {
      "id": "egg_aleketr_dragon_watcher",
      "category": "diplomacy",
      "title": "仰望云海的观龙客",
      "seasonTag": "奇客",
      "description": "酒馆屋顶坐着一名背单筒望远镜、怀抱三册《利维希德龙裔风物志》的奇客 Aleketr。他毕生心愿便是亲眼见一位「角弯如新月、尾带银鳞、最好还会用龙威训人的云端龙娘使节」；为攒观龙旅费，他倒在南北列国间练出了一身顶级的外交与统兵本事。",
      "choices": [
        {
          "id": "recruit_aleketr_feast",
          "label": "置办观龙席位，延请 Aleketr 入幕",
          "hint": "花 20 金设席，招揽 Aleketr（外交赠礼+8、商约+25%金；统兵法/特兵攻+20%且魔耗-30%）",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_aleketr",
              "name": "Aleketr",
              "title": "云端龙裔鉴赏家",
              "race": "human",
              "role": "general",
              "command": 9,
              "stewardship": 6,
              "diplomacy": 10,
              "upkeepGold": 9,
              "hireCostGold": 120,
              "injuredMonthsLeft": 0,
              "bio": "背着单筒望远镜与三册《利维希德龙裔风物志》游历北陆的怪才，毕生心愿是亲眼见一位角弯如新月、尾带银鳞的云端龙娘使节。为了攒观龙旅费，他练就了冠绝一时的高阶外交与法术军团指挥手腕。",
              "trait": "云端龙威：在册外交赠礼+8好感、商约+25%金；统兵法/特兵攻+20%(见龙使+30%)且魔耗-30%"
            },
            "resourceDelta": {
              "gems": 1
            },
            "reputationDelta": 4,
            "storyFlag": "flag:egg_aleketr",
            "summaryText": "Aleketr 激动地合上龙裔考据手册，当即应允效忠，只求将来云端使节降临时能站前排。"
          }
        },
        {
          "id": "recruit_aleketr_invite",
          "label": "以诚相邀，约定他日共迎云端龙使",
          "hint": "不费金库，招揽 Aleketr 入幕",
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_aleketr",
              "name": "Aleketr",
              "title": "云端龙裔鉴赏家",
              "race": "human",
              "role": "general",
              "command": 9,
              "stewardship": 6,
              "diplomacy": 10,
              "upkeepGold": 9,
              "hireCostGold": 120,
              "injuredMonthsLeft": 0,
              "bio": "背着单筒望远镜与三册《利维希德龙裔风物志》游历北陆的怪才，毕生心愿是亲眼见一位角弯如新月、尾带银鳞的云端龙娘使节。为了攒观龙旅费，他练就了冠绝一时的高阶外交与法术军团指挥手腕。",
              "trait": "云端龙威：在册外交赠礼+8好感、商约+25%金；统兵法/特兵攻+20%(见龙使+30%)且魔耗-30%"
            },
            "storyFlag": "flag:egg_aleketr",
            "summaryText": "听到领地有朝一日或许能招来利维希德使节，Aleketr 眼睛一亮，拎着望远镜便随你回了营。"
          }
        },
        {
          "id": "toast_aleketr",
          "label": "请饮一杯麦酒，听完三百页龙娘考据",
          "hint": "礼送奇客，换声望与治安",
          "outcome": {
            "reputationDelta": 3,
            "orderDelta": 1,
            "storyFlag": "flag:egg_aleketr_met",
            "summaryText": "Aleketr 眉飞色舞地讲完三百页龙角美学，心满意足地背起望远镜奔赴下一座高塔。"
          }
        }
      ]
    },
    "nameTriggers": ["aleketr"],
    "naturalConditions": {
      "minTurn": 6,
      "anyConditionGroup": [
        { "requiresAnyBuilding": ["tavern", "arcane_spire"] },
        { "requiresMinRelics": 1 },
        { "requiresSeenAny": ["hid_livihid_envoy"] }
      ]
    }
  },
  {
    "event": {
      "id": "egg_yusang_three_agents",
      "category": "economy",
      "title": "三尊自律使魔的主人",
      "seasonTag": "巧匠",
      "description": "工坊角落里，端着冷麦酒、眼下挂着淡淡青影的怪才御桑天陌上从不亲手敲一颗铆钉，而是同时驱策三尊自律炼金使魔通宵干活——凌空统筹全局的黄铜球仪「反重力（Antigravity）」、伏案精修长卷公文的银羽笔偶「克劳德（Claude）」、连夜改写城防与锻炉底层铭文的齿轮铁匣「法典机（Codex）」。他本人则专职批审蓝图，顺便祈祷今晚魔能额度别见底。",
      "choices": [
        {
          "id": "recruit_yusang_lab",
          "label": "拨付工坊与魔晶配额，聘为多灵构装执政官",
          "hint": "花 25 金添置器材，招揽御桑天陌上（工期-1月、工业产出+20%、建筑维护-20%）",
          "cost": {
            "gold": 25
          },
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_yusang",
              "name": "御桑天陌上",
              "title": "多灵构装执政官",
              "race": "human",
              "role": "engineer",
              "command": 6,
              "stewardship": 10,
              "diplomacy": 8,
              "upkeepGold": 10,
              "hireCostGold": 130,
              "injuredMonthsLeft": 0,
              "bio": "端着冷麦酒、眼下带着淡淡青影的工坊奇才，常年同时驱策「反重力（Antigravity）」「克劳德（Claude）」「法典机（Codex）」三尊自律炼金使魔并行赶工。他自己专职批审蓝图，只盼魔能额度撑到天亮。",
              "trait": "三使魔并行：在册时全领施工工期额外-1月、工业产出+20%、建筑维护费-20%"
            },
            "resourceDelta": {
              "tools": 4,
              "magicMaterials": 2
            },
            "storyFlag": "flag:egg_yusang",
            "summaryText": "三尊使魔齐刷刷在工坊排开阵势，反重力定下排期，克劳德起草账目，法典机当晚便改好了炉膛铭文。"
          }
        },
        {
          "id": "recruit_yusang_coffee",
          "label": "只备一壶浓麦酒，请他带着三尊使魔入幕",
          "hint": "不费金库，招揽御桑天陌上",
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_yusang",
              "name": "御桑天陌上",
              "title": "多灵构装执政官",
              "race": "human",
              "role": "engineer",
              "command": 6,
              "stewardship": 10,
              "diplomacy": 8,
              "upkeepGold": 10,
              "hireCostGold": 130,
              "injuredMonthsLeft": 0,
              "bio": "端着冷麦酒、眼下带着淡淡青影的工坊奇才，常年同时驱策「反重力（Antigravity）」「克劳德（Claude）」「法典机（Codex）」三尊自律炼金使魔并行赶工。他自己专职批审蓝图，只盼魔能额度撑到天亮。",
              "trait": "三使魔并行：在册时全领施工工期额外-1月、工业产出+20%、建筑维护费-20%"
            },
            "storyFlag": "flag:egg_yusang",
            "summaryText": "御桑天陌上接过麦酒长舒一口气，拍拍身旁三尊嗡嗡作响的使魔，正式入驻领地工坊。"
          }
        },
        {
          "id": "borrow_yusang_blueprint",
          "label": "向三尊构装体讨教几页工坊蓝图后作别",
          "hint": "收下工具与金币，不强留奇客",
          "outcome": {
            "resourceDelta": {
              "tools": 2,
              "gold": 20
            },
            "storyFlag": "flag:egg_yusang_met",
            "summaryText": "克劳德唰唰誊出三页工坊省料图样，法典机顺手修好了工坊门轴，一行人随后赶往下一座城邦。"
          }
        }
      ]
    },
    "nameTriggers": ["御桑天陌上", "御桑", "yusang"],
    "naturalConditions": {
      "minTurn": 5,
      "requiresAnyBuilding": ["workshop", "forge", "tavern"]
    }
  },
  {
    "event": {
      "id": "egg_suethekitten_white_fox",
      "category": "world",
      "title": "寻访雪狐的林间行者",
      "seasonTag": "雪踪",
      "description": "薄雪初歇，巡林卒在密林古树下遇见一位蹲着用烤鱼干和银梳哄着三只圆滚滚雪白狐狸的旅人 suethekitten。他怀里揣着画满蓬松白尾的《北陆雪狐图鉴》，为追一只传说中的九尾白狐一路循脚印来到庄园外，顺手画下整片林区的斥候暗道，只求一张在林里合法投喂白狐的手谕。",
      "choices": [
        {
          "id": "recruit_suethekitten_feast",
          "label": "颁布护狐林令并备足烤鱼干，聘为雪野斥候长",
          "hint": "花 20 金设哨，招揽 suethekitten（木/药+25%；统兵机动+1、无视严冬减速、视野3格）",
          "cost": {
            "gold": 20
          },
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_suethekitten",
              "name": "suethekitten",
              "title": "雪尾寻狐客",
              "race": "human",
              "role": "general",
              "command": 9,
              "stewardship": 7,
              "diplomacy": 8,
              "upkeepGold": 8,
              "hireCostGold": 110,
              "injuredMonthsLeft": 0,
              "bio": "腰间常揣烤鱼干、银梳与画满蓬松白尾的《北陆雪狐图鉴》，立誓踏遍双大陆寻访九尾白狐。哪怕兵临城下，只要林缘掠过一抹雪白狐尾也会先掏出画本；营帐外总蹲着几只被喂得圆滚滚的雪狐替他放哨探路。",
              "trait": "霜狐斥候：在册时木/草药采集+25%；统兵机动+1、无视严冬减速、探索视野扩至3格"
            },
            "resourceDelta": {
              "herbs": 6
            },
            "orderDelta": 2,
            "storyFlag": "flag:egg_suethekitten",
            "summaryText": "护狐手谕盖下印章，suethekitten 心满意足地领了烤鱼干，三只白狐也跟着溜进了军营。"
          }
        },
        {
          "id": "recruit_suethekitten_free",
          "label": "许他在林间自由寻狐，邀他兼领边哨",
          "hint": "不费金库，招揽 suethekitten 入幕",
          "outcome": {
            "grantCharacter": {
              "id": "egg_char_suethekitten",
              "name": "suethekitten",
              "title": "雪尾寻狐客",
              "race": "human",
              "role": "general",
              "command": 9,
              "stewardship": 7,
              "diplomacy": 8,
              "upkeepGold": 8,
              "hireCostGold": 110,
              "injuredMonthsLeft": 0,
              "bio": "腰间常揣烤鱼干、银梳与画满蓬松白尾的《北陆雪狐图鉴》，立誓踏遍双大陆寻访九尾白狐。哪怕兵临城下，只要林缘掠过一抹雪白狐尾也会先掏出画本；营帐外总蹲着几只被喂得圆滚滚的雪狐替他放哨探路。",
              "trait": "霜狐斥候：在册时木/草药采集+25%；统兵机动+1、无视严冬减速、探索视野扩至3格"
            },
            "storyFlag": "flag:egg_suethekitten",
            "summaryText": "suethekitten 听闻领地林深雪静，当即签下斥候文书，兴冲冲地往树冠最密处去了。"
          }
        },
        {
          "id": "grant_fox_shelter",
          "label": "准建喂狐木棚，换取林道暗图后道别",
          "hint": "收下木材、草药与治安增益",
          "outcome": {
            "resourceDelta": {
              "wood": 15,
              "herbs": 4
            },
            "orderDelta": 2,
            "storyFlag": "flag:egg_suethekitten_met",
            "summaryText": "林边多了一座放着干鱼的小木棚，suethekitten 留下详尽的密林草图，继续追着雪地脚印北行。"
          }
        }
      ]
    },
    "nameTriggers": ["suethekitten", "白狐"],
    "naturalConditions": {
      "minTurn": 6,
      "anyConditionGroup": [
        { "requiresAnyBuilding": ["lumber_camp", "archery_range", "tavern"] },
        { "minTurn": 8, "requiresAnySeason": ["winter"] }
      ]
    }
  }
]


static func get_easter_egg_event_library() -> Array:
	return EASTER_EGG_EVENT_LIBRARY.duplicate(true)


static func _has_active_building(state: Dictionary, btype: String) -> bool:
	for dist_var in state.get("districts", []):
		var dist: Dictionary = dist_var
		for slot_var in dist.get("buildings", []):
			var slot: Dictionary = slot_var
			if str(slot.get("type", "")) == btype and int(float(slot.get("activeLevel", 0))) > 0:
				return true
	return false


static func _has_roster_member(state: Dictionary, char_id: String) -> bool:
	for mem_var in state.get("roster", []):
		if str((mem_var as Dictionary).get("id", "")) == char_id:
			return true
	return false


static func _matches_conditions(
	cond: Dictionary,
	state: Dictionary,
	stage_rank: int,
	empire_established: bool,
	seen_ids: Array
) -> bool:
	var turn := int(float(state.get("turn", 1)))
	if int(cond.get("minTurn", 0)) > turn:
		return false
	if cond.has("minStage") and stage_rank < int(STAGE_ORDER.get(str(cond["minStage"]), 0)):
		return false
	if bool(cond.get("requiresEmpire", false)) and not empire_established:
		return false

	if cond.has("requiresSeenAll"):
		for req_id in cond["requiresSeenAll"]:
			if not seen_ids.has(str(req_id)):
				return false

	if cond.has("requiresSeenAny"):
		var any_seen := false
		for req_id in cond["requiresSeenAny"]:
			if seen_ids.has(str(req_id)):
				any_seen = true
				break
		if not any_seen:
			return false

	if cond.has("requiresAnyRosterId"):
		var any_roster := false
		for cid in cond["requiresAnyRosterId"]:
			if _has_roster_member(state, str(cid)):
				any_roster = true
				break
		if not any_roster:
			return false

	if cond.has("requiresAnyBuilding"):
		var any_bldg := false
		for btype in cond["requiresAnyBuilding"]:
			if _has_active_building(state, str(btype)):
				any_bldg = true
				break
		if not any_bldg:
			return false

	if cond.has("requiresAllBuildingGroups"):
		for group_var in cond["requiresAllBuildingGroups"]:
			var group_ok := false
			for btype in (group_var as Array):
				if _has_active_building(state, str(btype)):
					group_ok = true
					break
			if not group_ok:
				return false

	var res: Dictionary = state.get("resources", {})
	if cond.has("requiresMinRelics") and float(res.get("relics", 0)) < float(cond["requiresMinRelics"]):
		return false
	if cond.has("requiresMinHerbs") and float(res.get("herbs", 0)) < float(cond["requiresMinHerbs"]):
		return false

	if cond.has("requiresMinOwnedHexes"):
		var owned := 0
		for h_var in state.get("hexes", []):
			if (h_var as Dictionary).get("ownerId", null) == "player":
				owned += 1
		if owned < int(cond["requiresMinOwnedHexes"]):
			return false

	if bool(cond.get("requiresAnyExploredRuin", false)):
		var has_ruin := false
		for h_var in state.get("hexes", []):
			var h: Dictionary = h_var
			if str(h.get("nodeType", "")) == "ancient_ruin" and bool(h.get("ruinExplored", false)):
				has_ruin = true
				break
		if not has_ruin:
			return false

	if cond.has("requiresAnyZoneOwned"):
		var target_zones: Array = cond["requiresAnyZoneOwned"]
		var zone_ok := false
		for h_var in state.get("hexes", []):
			var h: Dictionary = h_var
			if h.get("ownerId", null) == "player" and target_zones.has(str(h.get("zone", ""))):
				zone_ok = true
				break
		if not zone_ok:
			return false

	if cond.has("requiresAnyRace"):
		var race_key := str(state.get("race", "human"))
		if not (cond["requiresAnyRace"] as Array).has(race_key):
			return false

	if cond.has("requiresAnySeason"):
		var season_key := str(state.get("season", ""))
		if not (cond["requiresAnySeason"] as Array).has(season_key):
			return false

	if cond.has("anyConditionGroup"):
		var any_group := false
		for sub_var in cond["anyConditionGroup"]:
			if _matches_conditions(sub_var as Dictionary, state, stage_rank, empire_established, seen_ids):
				any_group = true
				break
		if not any_group:
			return false

	return true


static func _matches_name_triggers(keywords: Array, state: Dictionary) -> bool:
	var haystacks: Array[String] = [
		str(state.get("lordName", "")).to_lower(),
		str(state.get("manorName", "")).to_lower(),
		str((state.get("heir", {}) as Dictionary).get("name", "")).to_lower(),
	]
	for leg_var in state.get("legions", []):
		var leg: Dictionary = leg_var
		if str(leg.get("ownerId", "")) == "player":
			haystacks.append(str(leg.get("name", "")).to_lower())
	for kw in keywords:
		var needle := str(kw).to_lower()
		if needle.is_empty():
			continue
		for hay in haystacks:
			if hay.find(needle) >= 0:
				return true
	return false


static func _pick_from_pool(pool: Array, roll_fn: Callable) -> Dictionary:
	var pick_roll := float(roll_fn.call())
	var bounded_roll := 0.0
	if is_finite(pick_roll):
		bounded_roll = clampf(pick_roll, 0.0, 0.999999)
	var index := int(floor(bounded_roll * float(pool.size())))
	if index < 0:
		index = 0
	if index >= pool.size():
		index = pool.size() - 1
	return (pool[index] as Dictionary).duplicate(true)


static func pick_month_event(state: Dictionary, roll_fn: Callable) -> Variant:
	var turn := int(float(state.get("turn", 1)))
	if turn <= 1:
		return null
	var trigger := float(roll_fn.call())
	if trigger >= 0.45:
		return null

	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_rank := int(STAGE_ORDER.get(stage_key, 0))
	var empire: Dictionary = state.get("empire", {})
	var empire_established := bool(empire.get("established", false))
	var season_key := str(state.get("season", ""))
	var seen_ids: Array = state.get("seenEventIds", [])

	# 层 1：起名暗号直通彩蛋（turn >= 4）
	if turn >= 4:
		var egg_named: Array = []
		for e_entry in EASTER_EGG_EVENT_LIBRARY:
			var e_def: Dictionary = e_entry
			var e_evt: Dictionary = e_def.get("event", {})
			var e_id := str(e_evt.get("id", ""))
			if seen_ids.has(e_id):
				continue
			if _matches_name_triggers(e_def.get("nameTriggers", []), state):
				egg_named.append(e_evt)
		if not egg_named.is_empty():
			return _pick_from_pool(egg_named, roll_fn)

	# 层 2：主线隐藏暗史剧情链
	var eligible_hidden: Array = []
	for h_entry in HIDDEN_EVENT_LIBRARY:
		var h_def: Dictionary = h_entry
		var h_evt: Dictionary = h_def.get("event", {})
		var h_id := str(h_evt.get("id", ""))
		if seen_ids.has(h_id):
			continue
		if h_def.has("season") and str(h_def["season"]) != season_key:
			continue
		if _matches_conditions(h_def, state, stage_rank, empire_established, seen_ids):
			eligible_hidden.append(h_evt)

	if not eligible_hidden.is_empty():
		return _pick_from_pool(eligible_hidden, roll_fn)

	# 层 3：自然建筑/行为低概率邂逅彩蛋（复用 trigger < 0.14，不额外消耗 roll_fn）
	if trigger < 0.14:
		var egg_natural: Array = []
		for e_entry in EASTER_EGG_EVENT_LIBRARY:
			var e_def: Dictionary = e_entry
			var e_evt: Dictionary = e_def.get("event", {})
			var e_id := str(e_evt.get("id", ""))
			if seen_ids.has(e_id):
				continue
			var nat_cond: Dictionary = e_def.get("naturalConditions", {})
			if _matches_conditions(nat_cond, state, stage_rank, empire_established, seen_ids):
				egg_natural.append(e_evt)
		if not egg_natural.is_empty():
			return _pick_from_pool(egg_natural, roll_fn)

	# 层 4：常规 30 个事件池

	var eligible: Array = []
	for entry in EVENT_LIBRARY:
		var def: Dictionary = entry
		if int(def.get("minTurn", 0)) > turn:
			continue
		if def.has("minStage") and stage_rank < int(STAGE_ORDER.get(str(def["minStage"]), 0)):
			continue
		if bool(def.get("requiresEmpire", false)) and not empire_established:
			continue
		if def.has("season") and str(def["season"]) != season_key:
			continue
		var evt: Dictionary = def.get("event", {})
		var evt_id := str(evt.get("id", ""))
		if not bool(def.get("repeatable", false)) and seen_ids.has(evt_id):
			continue
		eligible.append(evt)

	if eligible.is_empty():
		return null
	return _pick_from_pool(eligible, roll_fn)
