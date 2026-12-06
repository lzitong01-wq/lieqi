class_name DialogueData
extends RefCounted
## 读取 assets/dialogues/0000~0005.csv
## 列：TEXTID,TEXT,NEXTTEXTID,AFFILIATUION
## AFFILIATUION：0 村民 / 1 玩家 / 2 第二关的怪 / 3 蘑菇大王 / 4 非角色文本

const FILE_COUNT := 6
const NAMES := {
	0: "村民",
	1: "玩家",
	2: "魔物",
	3: "蘑菇大王",
	4: "旁白",
}


static func path_for(index: int) -> String:
	return "res://assets/dialogues/%04d.csv" % index


static func load_csv(index: int) -> Dictionary:
	var result := {"entries": {}, "start": 0}
	var path := path_for(index)
	if not FileAccess.file_exists(path):
		return result
	var text := FileAccess.get_file_as_string(path)
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var entries := {}
	var start := 0
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "":
			continue
		if line.begins_with("\"") and line.ends_with("\""):
			line = line.substr(1, line.length() - 2)
		var parts := line.split(",", true)
		if parts.size() < 4:
			continue
		if parts[0].strip_edges() == "TEXTID":
			continue
		var id := int(parts[0].strip_edges())
		if id <= 0:
			continue
		var aff := int(parts[parts.size() - 1].strip_edges())
		var next := int(parts[parts.size() - 2].strip_edges())
		# 中间的列合并为文本（允许文本里出现英文逗号）
		var text_parts := PackedStringArray()
		for i in range(1, parts.size() - 2):
			text_parts.append(parts[i])
		var line_text := ",".join(text_parts).strip_edges()
		entries[id] = {"text": line_text, "next": next, "aff": aff}
		if start == 0:
			start = id
	result["entries"] = entries
	result["start"] = start
	return result


static func speaker_name(aff: int) -> String:
	return str(NAMES.get(aff, ""))
