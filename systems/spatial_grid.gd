class_name SpatialGrid
extends RefCounted
## 2D XZ spatial hash grid over [-760, 760] with zero-allocation hot-path query buffers.

const MAP_HALF: float = 760.0
const CELL_SIZE: float = 32.0
const GRID_DIM: int = 48

var _cells: Array[Array] = []
var _entity_cell: Dictionary = {} # entity_id -> cell_idx
var _entity_pos: Dictionary = {} # entity_id -> Vector3
var _entity_cat: Dictionary = {} # entity_id -> String
var _query_buf: Array[int] = []


func _init() -> void:
	_cells.resize(GRID_DIM * GRID_DIM)
	for i: int in range(_cells.size()):
		_cells[i] = []


func clear() -> void:
	for i: int in range(_cells.size()):
		_cells[i].clear()
	_entity_cell.clear()
	_entity_pos.clear()
	_entity_cat.clear()


func _pos_to_cell(pos: Vector3) -> int:
	var cx: int = clampi(int((pos.x + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	var cz: int = clampi(int((pos.z + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	return cz * GRID_DIM + cx


func insert_or_update(entity_id: int, pos: Vector3, category: String = "generic") -> void:
	var new_cell: int = _pos_to_cell(pos)
	if _entity_cell.has(entity_id):
		var old_cell: int = int(_entity_cell[entity_id])
		if old_cell != new_cell:
			_cells[old_cell].erase(entity_id)
			_cells[new_cell].append(entity_id)
			_entity_cell[entity_id] = new_cell
	else:
		_cells[new_cell].append(entity_id)
		_entity_cell[entity_id] = new_cell
	_entity_pos[entity_id] = pos
	_entity_cat[entity_id] = category


func remove(entity_id: int) -> void:
	if not _entity_cell.has(entity_id):
		return
	var cell: int = int(_entity_cell[entity_id])
	_cells[cell].erase(entity_id)
	_entity_cell.erase(entity_id)
	_entity_pos.erase(entity_id)
	_entity_cat.erase(entity_id)


func query_radius(center: Vector3, radius: float, category_filter: String = "") -> Array[int]:
	_query_buf.clear()
	var r2: float = radius * radius
	var min_x: int = clampi(int((center.x - radius + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	var max_x: int = clampi(int((center.x + radius + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	var min_z: int = clampi(int((center.z - radius + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	var max_z: int = clampi(int((center.z + radius + MAP_HALF) / CELL_SIZE), 0, GRID_DIM - 1)
	for cz: int in range(min_z, max_z + 1):
		var row_off: int = cz * GRID_DIM
		for cx: int in range(min_x, max_x + 1):
			var bucket: Array = _cells[row_off + cx]
			for i: int in range(bucket.size()):
				var eid: int = int(bucket[i])
				if not category_filter.is_empty() and str(_entity_cat.get(eid, "")) != category_filter:
					continue
				var p: Vector3 = _entity_pos[eid]
				var dx: float = p.x - center.x
				var dz: float = p.z - center.z
				if dx * dx + dz * dz <= r2:
					_query_buf.append(eid)
	return _query_buf


func get_stats() -> Dictionary:
	var non_empty: int = 0
	for i: int in range(_cells.size()):
		if not _cells[i].is_empty():
			non_empty += 1
	return {
		"entity_count": _entity_cell.size(),
		"active_cells": non_empty,
		"total_cells": _cells.size(),
	}
