class_name ObjectPool
extends Node

## Generic reusable node pool to avoid per-frame allocations on mobile devices.

var _factory: Callable
var _parent: Node
var _available: Array[Node] = []
var _active: Array[Node] = []
var _max_size: int = 64


func setup(factory: Callable, parent_node: Node, initial_count: int = 0, max_size: int = 64) -> void:
	_factory = factory
	_parent = parent_node
	_max_size = maxi(1, max_size)
	if initial_count > 0:
		prewarm(initial_count)


func prewarm(count: int) -> void:
	for i in range(count):
		if _available.size() + _active.size() >= _max_size:
			break
		var node: Node = _create_instance()
		if node == null:
			continue
		_deactivate_node(node)
		_available.append(node)


func acquire() -> Node:
	var node: Node = null
	while not _available.is_empty():
		var candidate: Node = _available.pop_back()
		if is_instance_valid(candidate):
			node = candidate
			break
	if node == null:
		if _active.size() < _max_size:
			node = _create_instance()
		elif not _active.is_empty():
			# Recycle oldest active node when pool cap is reached.
			node = _active.pop_front()
	if node == null:
		return null
	_activate_node(node)
	_active.append(node)
	return node


func release(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var idx: int = _active.find(node)
	if idx >= 0:
		_active.remove_at(idx)
	_deactivate_node(node)
	if not _available.has(node):
		_available.append(node)


func release_all() -> void:
	for node in _active.duplicate():
		release(node)


func clear_pool() -> void:
	for node in _active:
		if is_instance_valid(node):
			node.queue_free()
	for node in _available:
		if is_instance_valid(node):
			node.queue_free()
	_active.clear()
	_available.clear()


func get_active_count() -> int:
	return _active.size()


func get_available_count() -> int:
	return _available.size()


func _create_instance() -> Node:
	if not _factory.is_valid():
		return null
	var instance: Variant = _factory.call()
	if not (instance is Node):
		return null
	var node: Node = instance as Node
	if is_instance_valid(_parent) and node.get_parent() == null:
		_parent.add_child(node)
	return node


func _activate_node(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_INHERIT
	if node is CanvasItem:
		(node as CanvasItem).visible = true


func _deactivate_node(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is CanvasItem:
		(node as CanvasItem).visible = false
