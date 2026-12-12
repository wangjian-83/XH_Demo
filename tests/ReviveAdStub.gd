extends "res://Assets/Scripts/Core/platform/AdService.gd"

var Responses: Array = []
var requestIds: Array = []
var resolvedRequestIds: Array = []


func ShowRewarded(requestId: String = "") -> Dictionary:
	requestIds.append(requestId)
	await get_tree().process_frame
	var _response: Dictionary = Responses.pop_front()
	var _resolvedId: String = requestId if not requestId.is_empty() else "auto_%d" % requestIds.size()
	resolvedRequestIds.append(_resolvedId)
	_response["requestId"] = _resolvedId
	return _response
