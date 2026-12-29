class_name WorldSession
extends RefCounted

signal Entered(info: Dictionary)
signal Left(reason: String)

var sessionId: String = ''
var planeId: String = 'local'
var active: bool = false
var authority: WorldAuthority = null


func SessionMode() -> String:
	return 'local'


func Enter(_options: Dictionary = {}) -> Dictionary:
	return {'ok': false, 'error': 'notImplemented'}


func Leave(_reason: String = 'manual') -> void:
	pass


func SwitchPlane(_targetPlaneId: String) -> Dictionary:
	return {'ok': false, 'error': 'notImplemented'}


func Authority() -> WorldAuthority:
	return authority


func ApplyCommand(cmd: Dictionary) -> Dictionary:
	if authority != null:
		return authority.ApplyCommand(cmd)
	return {'ok': false, 'error': 'notActive'}


func Tick(dt: float) -> Array:
	if authority != null:
		return authority.Tick(dt)
	return []


func IsActive() -> bool:
	return active
