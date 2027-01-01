class_name DarkInventoryStorage
extends RefCounted
## One storage container of the Deltarune dark-world inventory (Kristal `Inventory.storages[id]`).
##
## `items` / `key_items` are compacted, sorted lists (adding appends, removing shifts later items
## up). `weapons` / `armors` are fixed-size, unsorted slot lists so equipment keeps its position
## and an equipped swap can put the old item back into the exact slot. `storage` is the disabled
## overflow storage (capacity 0 in the chapter 1 configuration).

var id : String = ""
var capacity : int = 0
var sorted : bool = true
var display_name : String = ""
var fallback : String = ""

var _slots : Array[String] = []


func _init(storage_id : String = "", p_capacity : int = 0, p_sorted : bool = true,
		p_display_name : String = "", p_fallback : String = "") -> void:
	id = storage_id
	capacity = maxi(0, p_capacity)
	sorted = p_sorted
	display_name = p_display_name
	fallback = p_fallback
	_reset_slots()


func _reset_slots() -> void:
	_slots.clear()
	if not sorted:
		_slots.resize(capacity)
		for i : int in range(capacity):
			_slots[i] = ""


func clear() -> void:
	_reset_slots()


func get_capacity() -> int:
	return capacity


func get_count() -> int:
	if sorted:
		return _slots.size()
	var count : int = 0
	for item_id : String in _slots:
		if not item_id.is_empty():
			count += 1
	return count


func is_empty() -> bool:
	return get_count() <= 0


func is_full() -> bool:
	if sorted:
		return _slots.size() >= capacity
	return get_count() >= capacity


## Zero-based slot access. Sorted storages return "" past the live count; unsorted storages
## return the fixed slot (or "" for an empty slot / out-of-range index).
func get_at(index : int) -> String:
	if index < 0:
		return ""
	if sorted:
		return _slots[index] if index < _slots.size() else ""
	return _slots[index] if index < _slots.size() else ""


func has_item(item_id : String) -> bool:
	for slot_id : String in _slots:
		if slot_id == item_id:
			return true
	return false


## Returns a list of every non-empty slot content in slot order.
func get_items() -> Array[String]:
	var result : Array[String] = []
	for item_id : String in _slots:
		if not item_id.is_empty():
			result.append(item_id)
	return result


## Adds a valid item to the first available location. Sorted storages append; unsorted
## storages use their first empty slot. Returns false when full.
func add(item_id : String) -> bool:
	if item_id.is_empty() or is_full():
		return false
	if sorted:
		_slots.append(item_id)
		return true
	for i : int in range(_slots.size()):
		if _slots[i].is_empty():
			_slots[i] = item_id
			return true
	return false


## Inserts at a zero-based slot. Sorted storages clamp to the end; unsorted storages require
## an explicit valid index and an empty slot.
func insert_at(index : int, item_id : String) -> bool:
	if item_id.is_empty() or is_full():
		return false
	if sorted:
		var at : int = clampi(index, 0, _slots.size())
		_slots.insert(at, item_id)
		return true
	if index < 0 or index >= capacity or not _slots[index].is_empty():
		return false
	_slots[index] = item_id
	return true


## Removes the zero-based slot. Sorted storages compact; unsorted storages clear the slot.
## Returns the removed item id ("" when the slot was empty / invalid).
func remove_at(index : int) -> String:
	if index < 0 or index >= _slots.size():
		return ""
	if sorted:
		if index >= _slots.size():
			return ""
		var removed : String = _slots[index]
		_slots.remove_at(index)
		return removed
	var removed_item : String = _slots[index]
	_slots[index] = ""
	return removed_item


## Sets a zero-based slot (empty item clears it). Sorted storages append when [param index] is
## at or past the end; otherwise replacing keeps the order.
func set_at(index : int, item_id : String) -> bool:
	if sorted:
		if item_id.is_empty():
			if index < 0 or index >= _slots.size():
				return false
			_slots.remove_at(index)
			return true
		if index < 0:
			return false
		if index >= _slots.size():
			if is_full():
				return false
			_slots.append(item_id)
			return true
		_slots[index] = item_id
		return true
	if index < 0 or index >= capacity:
		return false
	_slots[index] = item_id
	return true


## Replaces the contents from a saved array. `valid_ids` is the set of known item ids; unknown
## entries are dropped, overflow is truncated and duplicates are preserved.
func load_raw_array(raw : Array, valid_ids : Dictionary) -> void:
	_reset_slots()
	if sorted:
		for value : Variant in raw:
			var item_id : String = str(value)
			if item_id.is_empty() or not valid_ids.has(item_id):
				continue
			if _slots.size() >= capacity:
				break
			_slots.append(item_id)
		return
	for i : int in range(mini(raw.size(), capacity)):
		var item_id : String = str(raw[i])
		if item_id.is_empty() or not valid_ids.has(item_id):
			continue
		_slots[i] = item_id


## Serializes fixed slot arrays for both layouts so unsorted slot positions survive the save.
func to_save_array() -> Array[String]:
	if sorted:
		return get_items()
	var result : Array[String] = []
	for i : int in range(capacity):
		result.append(_slots[i] if i < _slots.size() else "")
	return result
