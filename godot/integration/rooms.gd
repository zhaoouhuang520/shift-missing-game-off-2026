extends RefCounted

const Loc = preload("res://integration/loc.gd")

const SEALS := ["gravity", "spirit", "dimension", "overload", "flight"]
const ROOMS := {
	"H0": ["空格站大厅", [0, 0], "hub", ["P00"]],
	"G1": ["倒挂茶厅", [-1, 0], "gravity", ["G01", "G02"]],
	"G2": ["断轨铜廊", [-2, 0], "gravity", ["G03", "G04"]],
	"G3": ["货运中转井", [-3, 0], "gravity", ["G05", "G07"]],
	"G4": ["三班高炉廊", [-4, 0], "gravity", ["G06", "G08"]],
	"G5": ["高炉交接王座", [-5, 0], "gravity", ["G09", "G10"]],
	"S1": ["月光签发厅", [1, 0], "spirit", ["S01", "S02"]],
	"S2": ["玻璃规章迷廊", [2, 0], "spirit", ["S03"]],
	"S3": ["紫网员工气闸", [3, 0], "spirit", ["S04", "S07"]],
	"S4": ["双层会签阳台", [4, 0], "spirit", ["S05", "S06", "S09"]],
	"S5": ["整夜审批王座", [5, 0], "spirit", ["S08", "S10"]],
	"D1": ["折页书柜厅", [5, 1], "dimension", ["D01"]],
	"D2": ["七号双面廊", [4, 1], "dimension", ["D02", "D05"]],
	"D3": ["收件柜的空心背面", [3, 1], "dimension", ["D03", "D06"]],
	"D4": ["倒挂双窗井", [2, 1], "dimension", ["D04", "D07"]],
	"D5": ["四锚点秘库王座", [1, 1], "dimension", ["D08", "D09"]],
	"R0": ["过载接入殿", [1, 2], "overload", ["R0"]],
	"R1": ["铜轨试刀廊", [2, 2], "overload", ["R1"]],
	"R2": ["高压破障井", [3, 2], "overload", ["R2"]],
	"K1": ["键缝破云井", [0, -2], "flight", []],
	"K2": ["盆栽藤蔓桥", [1, -2], "flight", []],
	"K3": ["定时云风廊", [2, -2], "flight", []],
	"K4": ["变墙风车塔", [3, -2], "flight", []],
	"K5": ["黄昏云端王座", [4, -2], "flight", []],
	"FIN": ["明日轮班总机", [0, 3], "hub", ["D10"]],
	"EP": ["桌面亮灯", [0, 4], "hub", ["D10"]],
}
const CHAINS := [
	["H0", "G1", "G2", "G3", "G4", "G5"],
	["H0", "S1", "S2", "S3", "S4", "S5", "D1", "D2", "D3", "D4", "D5", "R0", "R1", "R2"],
	["R2", "K1", "K2", "K3", "K4", "K5"],
	["H0", "FIN", "EP"],
]
const SHORTCUTS := {"G5":"H0", "S3":"H0", "D3":"H0", "K2":"S2", "K4":"H0"}
const BENCHES := ["H0", "G3", "S3", "D3", "R0", "K3"]
const TRAMS := ["H0", "G3", "S3", "D3", "R0", "K5"]
const CHAPTER_SEALS := {"G5":"gravity", "S5":"spirit", "D5":"dimension"}
const TITLES := {"gravity":"重力", "spirit":"灵魂", "dimension":"维度", "overload":"肉鸽", "flight":"飞行"}
const COLORS := {"hub":"d6b17b", "gravity":"e5be83", "spirit":"bca4d4", "dimension":"d4a36a", "overload":"e086c8", "flight":"9ed0d2"}
const INTRO := {"G2":"G2-01", "S1":"S1-01", "R0":"R0-01", "R1":"R1-01", "FIN":"FIN-01", "EP":"EP-01"}

static func title(id: String) -> String:
	return Loc.text("room." + id, str(ROOMS[id][0]))

static func sections(id: String) -> Array:
	return ROOMS[id][3]

static func is_sky(id: String) -> bool:
	return ROOMS.has(id) and ROOMS[id][2] == "flight"

static func hall(id: String) -> Dictionary:
	var wide := 1840 if id == "H0" else (1536 if id == "R1" else 1280)
	var layout := {
		"bounds": [-60, 40, wide + 60, 740], "spawn":[160, 600], "gravity":1,
		"platforms":[
			{"rect":[0,620,wide,60]}, {"rect":[0,80,wide,60]},
			{"rect":[-40,80,40,600]}, {"rect":[wide,80,40,600]}
		],
		"hazards":[], "doors":[], "objects":[], "theme":0 if id == "H0" else 4
	}
	return {"id":id, "name":title(id), "maps":{"2D":layout}, "hints":[]}

static func bench_checkpoint(pos: Array, gravity := 1.0) -> Dictionary:
	return {"id":"bench","kind":"checkpoint","pos":pos,"radius":50.0,"gravity":gravity}

static func fixture(id: String, label: String, pos: Array, kind: String, value: String = "", gravity: float = 0.0) -> Dictionary:
	var object := {"id":id, "kind":"exit", "label":label, "text":label, "route":kind, "destination":value, "pos":pos, "radius":50.0 if pos.size() == 2 else 1.25}
	if gravity != 0.0:
		object.gravity = gravity
	return object
