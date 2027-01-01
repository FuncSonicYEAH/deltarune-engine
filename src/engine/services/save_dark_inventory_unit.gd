class_name SaveDarkInventoryUnit
extends SaveUnit
## Save unit for the independent dark-world inventory/equipment state (static.json unit
## `"dark_inventory"`). It is registered beside [SaveInventoryZone] (the light-world GML
## inventories) so the two worlds have separate save data and never sync with each other.

var _get_service : Callable = Callable()


## get_service: Callable returning the current [DarkInventoryService] (or null when absent).
func _init(get_service : Callable = Callable()) -> void:
	_get_service = get_service


func _service() -> DarkInventoryService:
	if not _get_service.is_valid():
		return null
	return _get_service.call() as DarkInventoryService


func on_write() -> Variant:
	var service : DarkInventoryService = _service()
	if service == null:
		return {}
	return service.to_save_data()


func on_read(from : Variant) -> void:
	var service : DarkInventoryService = _service()
	if service == null:
		push_warning("Cannot read saved dark inventory because DarkInventoryService is not available.")
		return
	service.load_save_data(from)


func on_clear() -> void:
	var service : DarkInventoryService = _service()
	if service != null:
		service.reset()
