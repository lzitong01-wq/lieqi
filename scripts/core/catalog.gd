class_name Catalog
extends RefCounted
## 道具 / 小动物 / 商店 / 像素素材表。
## 名称与机制按《黑白棋改 (1)》2026.11.27 更新：
## 磐石→圣光、墙头草→风车、狗→石墩幼兽、青蛙→叶蛙、狐狸→绒尾灵鼬、狼→木灵狼。

const ITEM_ORDER: Array[String] = ["hammer", "vane", "shield", "rock", "bomb"]

const ITEMS := {
	"hammer": {
		"name": "锤子", "price": 5, "target": "board",
		"icon": "res://assets/art/pixel/items/item_01.png",
		"desc": "敲碎棋盘上的任意一个单位（圣光也能敲碎）。",
	},
	"vane": {
		"name": "风车", "price": 4, "target": "unit",
		"icon": "res://assets/art/pixel/items/item_05.png",
		"desc": "只要周围横竖斜 8 格内发生转变，自身就发生一次转变。持续整局。",
	},
	"shield": {
		"name": "圣盾", "price": 5, "target": "unit",
		"icon": "res://assets/art/pixel/items/item_02.png",
		"desc": "免疫一次转变，触发后消失。",
	},
	"rock": {
		"name": "圣光", "price": 13, "target": "unit",
		"icon": "res://assets/art/pixel/items/item_04.png",
		"desc": "永远无法被转变，但会被锤子敲碎，也会被炸弹炸掉。",
	},
	"bomb": {
		"name": "炸弹", "price": 20, "target": "board",
		"icon": "res://assets/art/pixel/items/item_03.png",
		"desc": "清除自身及周围 8 格的所有单位与蘑菇（特殊单位除外，圣光会被炸掉）。",
	},
}

const ANIMAL_ORDER: Array[int] = [
	ReversiEngine.UNIT_FROG, ReversiEngine.UNIT_DOG,
	ReversiEngine.UNIT_FOX, ReversiEngine.UNIT_WOLF,
]

const ANIMALS := {
	ReversiEngine.UNIT_VILLAGER: {
		"name": "村民", "price": 0,
		"icon": "res://assets/art/pixel/pieces/piece_01.png",
		"desc": "默认部署对象，没有特殊效果。",
	},
	ReversiEngine.UNIT_FROG: {
		"name": "叶蛙", "price": 5,
		"icon": "res://assets/art/pixel/pieces/piece_03.png",
		"desc": "免疫一次转化。",
	},
	ReversiEngine.UNIT_DOG: {
		"name": "石墩幼兽", "price": 3,
		"icon": "res://assets/art/pixel/pieces/piece_02.png",
		"desc": "以自身为中心，随机把相邻的 1 个敌方单位转化为我方单位（只触发一次）。",
	},
	ReversiEngine.UNIT_FOX: {
		"name": "绒尾灵鼬", "price": 15,
		"icon": "res://assets/art/pixel/pieces/piece_04.png",
		"desc": "部署时直接变成敌方单位，随后我方获得一个额外回合。",
	},
	ReversiEngine.UNIT_WOLF: {
		"name": "木灵狼", "price": 8,
		"icon": "res://assets/art/pixel/pieces/piece_05.png",
		"desc": "可以把新的木灵狼放到旧的木灵狼所在位置（覆盖），新狼按转化规则部署。",
	},
}

## 小动物编号 → 素材列（1..5）：村民、石墩幼兽、叶蛙、绒尾灵鼬、木灵狼
const PIECE_COLUMN := {
	ReversiEngine.UNIT_VILLAGER: 1,
	ReversiEngine.UNIT_FROG: 3,
	ReversiEngine.UNIT_DOG: 2,
	ReversiEngine.UNIT_FOX: 4,
	ReversiEngine.UNIT_WOLF: 5,
}

const ITEM_BASE := "res://assets/art/pixel/items/item_base.png"
const MUSHROOM_TEXTURE := "res://assets/art/pixel/mushroom.png"

const SWAP_ITEM_COST := 15
const SWAP_ANIMAL_COST := 11
const START_COINS := 8


static func item_name(id: String) -> String:
	return str(ITEMS.get(id, {}).get("name", id))


static func item_price(id: String) -> int:
	return int(ITEMS.get(id, {}).get("price", 0))


static func item_icon(id: String) -> String:
	return str(ITEMS.get(id, {}).get("icon", "icon_info"))


static func item_target(id: String) -> String:
	return str(ITEMS.get(id, {}).get("target", "board"))


static func item_desc(id: String) -> String:
	return str(ITEMS.get(id, {}).get("desc", ""))


static func animal_name(unit: int) -> String:
	return str(ANIMALS.get(unit, {}).get("name", "村民"))


static func animal_price(unit: int) -> int:
	return int(ANIMALS.get(unit, {}).get("price", 0))


static func animal_icon(unit: int) -> String:
	return str(ANIMALS.get(unit, {}).get("icon", "icon_villager"))


static func animal_desc(unit: int) -> String:
	return str(ANIMALS.get(unit, {}).get("desc", ""))


## 棋盘上某个单位在某方时的像素棋子路径（我方第 1 行，侵蚀方第 2 行）。
static func piece_path(unit: int, color: int) -> String:
	var col: int = int(PIECE_COLUMN.get(unit, 1))
	var index := col if color == ReversiEngine.WHITE else col + 5
	return "res://assets/art/pixel/pieces/piece_%02d.png" % index


static func total_item_price() -> int:
	var total := 0
	for id in ITEM_ORDER:
		total += item_price(id)
	return total


## 按价格概率（价格 / 总价）随机抽取不重复的 count 种道具。
static func random_item_types(rng: RandomNumberGenerator, count: int = 3) -> Array[String]:
	var pool: Array[String] = []
	for id in ITEM_ORDER:
		pool.append(id)
	var picked: Array[String] = []
	var guard := 0
	while picked.size() < count and not pool.is_empty() and guard < 200:
		guard += 1
		var total := 0
		for id in pool:
			total += item_price(id)
		var roll := rng.randi_range(1, maxi(total, 1))
		var acc := 0
		var chosen := pool[pool.size() - 1]
		for id in pool:
			acc += item_price(id)
			if roll <= acc:
				chosen = id
				break
		picked.append(chosen)
		pool.erase(chosen)
	return picked
