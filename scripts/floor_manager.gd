class_name FloorManager
extends Node2D

const POOL_SIZE: int = 40
const SCREEN: float = 640.0
const SCREENS_ABOVE_CAMERA: float = 3.0
const SCREENS_BELOW_KILL: float = 2.0

@export var seed_value: int = 12345
@export var floor_scene: PackedScene

signal floor_reached(floor_number: int)

var generator: TowerGenerator = TowerGenerator.new()

var _pool: Array[Floor] = []
var _active: Array[Floor] = []
var _flow_active: bool = false


func _ready() -> void:
	generator.inner_left = ScreenFit.left(self) + Floor.WALL_WIDTH
	generator.inner_right = ScreenFit.right(self) - Floor.WALL_WIDTH
	generator.width_scale = 1.0 / ScreenFit.zoom()
	generator.setup(seed_value)
	for i in POOL_SIZE:
		_add_pool_node()
	_flow_active = GameFlow.state == GameFlow.State.PLAY
	GameFlow.state_changed.connect(_on_flow_state_changed)


func generate_and_recycle(camera_y: float, kill_line_y: float, force: bool = false) -> void:
	if not _flow_active and not force:
		return  # no pool churn outside PLAY (force = initial seeding by Main)
	_retire_below(kill_line_y)
	var top_limit: float = camera_y - SCREEN * (0.5 + SCREENS_ABOVE_CAMERA)
	while not _pool.is_empty() and generator.generated_top_y() > top_limit:
		_spawn(generator.next_floor())


## Debug: rebuilds the tower so `floor_number` is the only floor on screen (the seed is replayed, so the
## floors above it are the same ones a normal run would see). Returns its spec.
func jump_to_floor(floor_number: int) -> FloorSpec:
	while not _active.is_empty():
		var floor_node: Floor = _active.pop_back()
		floor_node.set_active(false)
		_pool.append(floor_node)
	generator.setup(seed_value)
	var spec: FloorSpec = null
	for i in floor_number:
		spec = generator.next_floor()
	_spawn(spec)
	return spec


func active_floor_count() -> int:
	return _active.size()


func pool_floor_count() -> int:
	return _pool.size()


func _spawn(spec: FloorSpec) -> void:
	var floor_node: Floor = _pool.pop_back()
	floor_node.neck_side = spec.neck_side
	floor_node.configure(spec.number, spec.width, spec.type, spec.theme)
	floor_node.position = Vector2(spec.x, spec.y)
	floor_node.set_active(true)
	_active.append(floor_node)


func _retire_below(kill_line_y: float) -> void:
	var limit: float = kill_line_y + SCREEN * SCREENS_BELOW_KILL
	while not _active.is_empty() and _active[0].position.y > limit:
		var floor_node: Floor = _active.pop_front()
		if floor_node.type == "breakable":
			# breakables never re-enter the pool: retire = free + fresh pool node
			floor_node.queue_free()
			_add_pool_node()
		else:
			floor_node.set_active(false)
			_pool.append(floor_node)


func _add_pool_node() -> void:
	var floor_node: Floor = floor_scene.instantiate()
	add_child(floor_node)
	floor_node.broken.connect(_on_floor_broken)
	floor_node.landed.connect(_on_floor_landed)
	floor_node.set_active(false)
	_pool.append(floor_node)


func _on_floor_broken(floor_node: Floor) -> void:
	# collapsed floor falls and frees itself (Floor._physics_process); keep pool size constant
	_active.erase(floor_node)
	_add_pool_node()


func _on_floor_landed(floor_node: Floor) -> void:
	floor_reached.emit(floor_node.number)


func _on_flow_state_changed(new_state: int) -> void:
	_flow_active = new_state == GameFlow.State.PLAY
