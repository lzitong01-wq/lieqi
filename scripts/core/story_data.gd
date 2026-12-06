class_name StoryData
extends RefCounted
## 三幕剧情与尾声（文本取自《黑白棋改》的占位对话，并补充了必要的旁白）。

const ACTS := {
	1: {
		"title": "第一幕 · 村子的求救",
		"subtitle": "侵蚀从村外蔓延进来",
		"bg": "res://assets/art/bg_story.png",
		"lines": [
			["旁白", "村子周围突然出现了侵蚀。被侵蚀的村民与动物会变成魔物，而且还会人传人。"],
			["村民", "救救我们吧……"],
			["玩家", "怪在哪？"],
			["村民", "就在村子外。"],
			["玩家", "那就出发吧。"],
		],
		"action": "那就出发吧",
		"next": "battle",
	},
	2: {
		"title": "第二幕 · 村外遭遇",
		"subtitle": "迷雾里传来窸窣声",
		"bg": "res://assets/art/bg_story_corrupt.png",
		"lines": [
			["旁白", "你穿过被侵蚀的田埂，一只圆滚滚的魔物拦住了去路。"],
			["玩家", "你就是蘑菇大王？"],
			["魔物", "我不是。"],
			["玩家", "我不信，纳命来！"],
		],
		"action": "进入战斗",
		"next": "battle",
	},
	3: {
		"title": "第三幕 · 蘑菇大王",
		"subtitle": "侵蚀的源头",
		"bg": "res://assets/art/bg_story_corrupt.png",
		"lines": [
			["旁白", "侵蚀的源头就在眼前——一顶巨大的蘑菇伞盖在雾里缓缓撑开。"],
			["玩家", "你就是蘑菇大王？"],
			["蘑菇大王", "是我。"],
			["玩家", "又想骗我，纳命来！"],
		],
		"action": "进入战斗",
		"next": "battle",
	},
	4: {
		"title": "尾声 · 雾散了",
		"subtitle": "村子恢复了平静",
		"bg": "res://assets/art/bg_story.png",
		"lines": [
			["旁白", "蘑菇大王倒下后，侵蚀像退潮一样散去，被救回的村民回到了田里。"],
			["玩家", "原来它真是蘑菇大王。"],
			["村民", "谢谢你，村子又回来了。"],
		],
		"action": "回到村子",
		"next": "menu",
	},
}


static func act(index: int) -> Dictionary:
	return ACTS.get(clampi(index, 1, 4), ACTS[1])
