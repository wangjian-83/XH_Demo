
module.exports = {
	mainPack: 'godot/main.br',
    executable: 'godot/godot',
	canvasResizePolicy: 1,
	args: [],
	
	mainWasm: 'godot/godot.wasm.br',
	godotModule: 'godot/godot.js',
	godotVersion: '4.5.2',
	godotTemplate: '',
	subpackages: ['godot'],
	forceTTAudioContext: true,
}		
