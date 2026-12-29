class_name LocalWorldSession extends 'res://Assets/Scripts/Core/authority/WorldSession.gd'

const LOCAL_AUTH_SCRIPT := preload('res://Assets/Scripts/Core/authority/LocalWorldAuthority.gd')
var sim: Variant = null

func Enter(options: Dictionary = {}) -> Dictionary:
	Leave('reenter')
	var _sim: Variant = options.get('sim', null)
	if _sim == null:
		var _factory: Variant = options.get('simFactory', null)
		if _factory is Callable and (_factory as Callable).is_valid():
			_sim = (_factory as Callable).call()
	if _sim == null:
		return {'ok': false, 'error': 'simMissing'}
	if options.has('config') and _sim.has_method('Setup'):
		_sim.call('Setup', options['config'], options.get('ports', {}))
	if options.has('map') and _sim.has_method('AttachWorld'):
		_sim.call('AttachWorld', options['map'], int(options.get('mapW', 0)), int(options.get('mapH', 0)))
	if options.has('interactShapes') and _sim.has_method('SetInteractShapes'):
		_sim.call('SetInteractShapes', options['interactShapes'])
	sim = _sim
	var _auth: Variant = LOCAL_AUTH_SCRIPT.new()
	_auth.call('Bind', sim)
	authority = _auth as WorldAuthority
	sessionId = str(options.get('sessionId', 'local_session'))
	planeId = str(options.get('planeId', 'local'))
	active = true
	var _info: Dictionary = {'ok': true, 'sessionId': sessionId, 'planeId': planeId, 'sim': sim, 'authority': authority}
	Entered.emit(_info)
	return _info

func Leave(reason: String = 'manual') -> void:
	var _wasActive: bool = active
	if authority != null and authority.has_method('Unbind'):
		authority.call('Unbind')
	if sim != null and sim.has_method('Teardown'):
		sim.call('Teardown')
	authority = null
	sim = null
	active = false
	if _wasActive:
		Left.emit(reason)

func Sim() -> Variant:
	return sim
