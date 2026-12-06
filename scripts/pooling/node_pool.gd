class_name NodePool
extends Node
## Per-level pool of reusable gameplay nodes: enemy shots (bone bolt, fireball), fire-rain drops and
## telegraph markers. Level adds one (like FxDirector); shooters ask NodePool.take() instead of
## instantiate() and the node hands itself back with NodePool.give_back() instead of queue_free().
##
## Same idea as FxDirector.Pool (made once, reused, nothing created per event once warm), but these
## items are taken on demand and handed back when spent, so the pool grows to the largest number
## alive at once and then stops instantiating.
##
## Pooled nodes stay children of the pool (never orphaned) and must provide:
##   pool_park()  - make it inert: hidden, no processing, no monitoring, timers stopped, no
##                  connections to the outside, far below the level;
##   pool_reuse() - put every field back to its just-instantiated value before the caller sets it up.
## Without a pool in the tree, or with NodePool.enabled false (tools/measure_pooling.gd), take()
## instantiates and give_back() frees, exactly as before pooling.

const GROUP: StringName = &"node_pool"
const META_SCENE: StringName = &"pool_scene"
const META_PARKED: StringName = &"pool_parked"
## Parked items wait here, far under every level.
const PARK_POSITION: Vector3 = Vector3(0.0, -1000.0, 0.0)

## Pooling switch for measuring; the game never turns it off.
static var enabled: bool = true
## Counters for tools/measure_pooling.gd and the tests (all pools, both modes).
static var instantiated: int = 0
static var freed: int = 0
static var reused: int = 0
static var released: int = 0

## Parked items kept per scene; a release beyond this frees the node.
@export var max_free_per_scene: int = 48

var _free: Dictionary = {}  # scene path -> Array[Node]

func _init() -> void:
	name = "NodePool"
	add_to_group(GROUP)

static func reset_counters() -> void:
	instantiated = 0
	freed = 0
	reused = 0
	released = 0

static func find(tree: SceneTree) -> NodePool:
	return tree.get_first_node_in_group(GROUP) as NodePool if tree != null else null

## A node of `scene`, inside the tree and ready to be set up. Pooled: a parked one reset with
## pool_reuse(), or a new one under the pool. Not pooled: a new one under `fallback_parent`.
static func take(context: Node, scene: PackedScene, fallback_parent: Node) -> Node:
	var pool: NodePool = find(context.get_tree()) if enabled else null
	if pool != null:
		return pool._take(scene)
	var node: Node = scene.instantiate()
	instantiated += 1
	fallback_parent.add_child(node)
	return node

## Hands a spent node back: parked in its pool, or freed when it is not pooled. Safe to call twice.
static func give_back(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or node.get_meta(META_PARKED, false):
		return
	var pool: NodePool = node.get_parent() as NodePool
	if pool != null and not node.is_inside_tree():
		return  # the level (and its pool) is being freed: the node goes with it
	if enabled and pool != null and node.has_meta(META_SCENE):
		pool._park(node)
		return
	freed += 1
	node.queue_free()

## Parked nodes of `scene` waiting for reuse (tests).
func free_count(scene: PackedScene) -> int:
	return (_free.get(scene.resource_path, []) as Array).size()

func _take(scene: PackedScene) -> Node:
	var list: Array = _free.get(scene.resource_path, [])
	while not list.is_empty():
		var parked: Node = list.pop_back()
		if is_instance_valid(parked):
			reused += 1
			parked.set_meta(META_PARKED, false)
			parked.call(&"pool_reuse")
			return parked
	var node: Node = scene.instantiate()
	instantiated += 1
	if not node.has_method(&"pool_park") or not node.has_method(&"pool_reuse"):
		push_error("NodePool: %s has no pool_park() / pool_reuse(); not pooled" % scene.resource_path)
	else:
		node.set_meta(META_SCENE, scene.resource_path)
	add_child(node)
	return node

func _park(node: Node) -> void:
	var path: String = node.get_meta(META_SCENE)
	var list: Array = _free.get_or_add(path, [])
	released += 1
	node.set_meta(META_PARKED, true)
	node.call(&"pool_park")
	if list.size() >= max_free_per_scene:
		freed += 1
		node.queue_free()
		return
	list.append(node)
