extends RefCounted
## Spatial controller navigation scoped to exactly one visible panel.
## Selection is transient; invoking the existing callbacks preserves all
## transaction/confirmation checks. Mouse focus behavior is unchanged.
var root: Control
var current: Control
var ring: Panel
var anchor:=Vector2.ZERO

func clear() -> void:
	if is_instance_valid(ring):
		ring.hide()
		ring.queue_free()
	ring=null
	root=null
	current=null
	anchor=Vector2.ZERO

func _enabled_item(list: ItemList,index: int) -> bool:
	return index>=0 and index<list.item_count and not list.is_item_disabled(index) and list.is_item_selectable(index)

func _list_has_items(list: ItemList) -> bool:
	for i in list.item_count:
		if _enabled_item(list,i): return true
	return false

func _collect(node: Node,out: Array[Control]) -> void:
	if node is CanvasItem and not node.is_visible_in_tree(): return
	if node is Button:
		if not node.disabled: out.append(node)
		return
	if node is ItemList:
		if _list_has_items(node): out.append(node)
		return
	if node is ScrollContainer:
		var children: Array[Control]=[]
		for child in node.get_children():
			if not child is ScrollBar: _collect(child,children)
		if children.is_empty():
			# Text-only news/history can be scrolled with the same D-pad.
			out.append(node)
		else:
			out.append_array(children)
		return
	for child in node.get_children(): _collect(child,out)

func choices() -> Array[Control]:
	var result: Array[Control]=[]
	if is_instance_valid(root) and root.is_visible_in_tree(): _collect(root,result)
	return result

var focus_tint := Color("#f5d684")

func _make_ring() -> void:
	ring=Panel.new()
	ring.name="ControllerSelection"
	ring.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ring.z_index=100
	var outline:=StyleBoxFlat.new()
	outline.bg_color=Color(0,0,0,0)
	outline.border_color=focus_tint
	outline.set_border_width_all(2)
	outline.anti_aliasing=false
	ring.add_theme_stylebox_override("panel",outline)
	root.add_child(ring)
	ring.hide()

func sync(panel: Control,preferred: Control=null) -> void:
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		clear()
		return
	var changed:=root!=panel or not is_instance_valid(ring)
	if changed:
		clear()
		root=panel
		_make_ring()
	var options:=choices()
	if options.is_empty():
		current=null
		ring.hide()
		return
	if not is_instance_valid(current) or current not in options:
		var choice:=options[0]
		if changed and is_instance_valid(preferred) and preferred in options:
			choice=preferred
		elif not changed:
			var nearest:=INF
			for item in options:
				var distance:=item.get_global_rect().get_center().distance_squared_to(anchor)
				if distance<nearest:
					nearest=distance
					choice=item
		_select(choice)
	else:
		_update_ring()

func _select(item: Control) -> void:
	current=item
	anchor=item.get_global_rect().get_center()
	var ancestor:=item.get_parent()
	while is_instance_valid(ancestor) and ancestor!=root:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(item)
		ancestor=ancestor.get_parent()
	_update_ring()

func _update_ring() -> void:
	if not is_instance_valid(current) or not current.is_visible_in_tree() or not is_instance_valid(ring):
		if is_instance_valid(ring): ring.hide()
		return
	var area:=current.get_global_rect()
	anchor=area.get_center()
	var ancestor:=current.get_parent()
	while is_instance_valid(ancestor) and ancestor!=root:
		if ancestor is ScrollContainer: area=area.intersection(ancestor.get_global_rect())
		ancestor=ancestor.get_parent()
	if not area.has_area():
		ring.hide()
		return
	ring.position=area.position-root.get_global_rect().position-Vector2(2,2)
	ring.size=area.size+Vector2(4,4)
	ring.show()

func _select_list(list: ItemList,index: int) -> void:
	list.select(index)
	list.item_selected.emit(index)
	list.ensure_current_is_visible()

func _move_list(list: ItemList,step: int) -> bool:
	var selected:=list.get_selected_items()
	var start:=selected[0] if not selected.is_empty() else (-1 if step>0 else list.item_count)
	var index:=start+step
	while index>=0 and index<list.item_count:
		if _enabled_item(list,index):
			_select_list(list,index)
			return true
		index+=step
	return false

func move(direction: Vector2) -> bool:
	if not is_instance_valid(root): return false
	sync(root)
	if not is_instance_valid(current): return false
	if absf(direction.y)>absf(direction.x):
		var step:=1 if direction.y>0 else -1
		if current is ItemList and _move_list(current,step): return true
		if current is ScrollContainer:
			var scroll: ScrollBar=current.get_v_scroll_bar()
			var value:=clampf(scroll.value+step*48.0,scroll.min_value,maxf(scroll.min_value,scroll.max_value-scroll.page))
			if not is_equal_approx(value,scroll.value):
				scroll.value=value
				return true
	var options:=choices()
	var center:=current.get_global_rect().get_center()
	var best: Control=null
	var score:=INF
	for item in options:
		if item==current: continue
		var offset:=item.get_global_rect().get_center()-center
		var forward:=offset.dot(direction)
		if forward<=1.0: continue
		var lateral:=absf(offset.cross(direction))
		var cost:=forward+lateral*2.25
		if cost<score:
			best=item
			score=cost
	if best==null and options.size()>1:
		# Wrap to the opposite edge; every enabled item remains reachable.
		score=INF
		for item in options:
			if item==current: continue
			var offset:=item.get_global_rect().get_center()-center
			var cost:=offset.dot(direction)+absf(offset.cross(direction))*0.40
			if cost<score:
				best=item
				score=cost
	if best==null: return false
	_select(best)
	return true

func confirm() -> bool:
	if not is_instance_valid(root) or not is_instance_valid(current): return false
	var previous_selection: Control=current
	sync(root)
	if not is_instance_valid(previous_selection) or current!=previous_selection: return false
	if current is Button:
		var button:=current as Button
		if button.disabled: return false
		# The same pressed callback as the mouse; no model calls here.
		if button.toggle_mode: button.set_pressed_no_signal(not button.button_pressed)
		button.pressed.emit()
		return true
	if current is ItemList:
		var list:=current as ItemList
		var selected:=list.get_selected_items()
		if not selected.is_empty() and _enabled_item(list,selected[0]):
			_select_list(list,selected[0])
			return true
		for i in list.item_count:
			if _enabled_item(list,i):
				_select_list(list,i)
				return true
	return false
