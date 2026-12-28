extends RefCounted
## 与海盗船共用的泥金顶点色和浮动权重，网格名与舰种、海防建筑键一一对应。
const LANDMARKS := ["shipyard", "lighthouse", "coastal_battery", "pirate_lair", "naval_academy"]
const VESSELS := ["sloop", "galley", "ballista", "heavy", "transport", "civilian", "merchant",
	"supply", "large_transport", "fireship", "ironclad", "steam_gunboat", "royal", "silvermoon", "wavebreaker", "ghost"]


static func meshes() -> Dictionary:
	var result := {}
	var scene := (load("res://assets/greyfir/admiralty.glb") as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		result[str(node.name)] = node.mesh
	scene.free()
	return result
