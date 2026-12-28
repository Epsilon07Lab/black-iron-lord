extends VBoxContainer
## 海军指令和商路在同一详情栏内，使用相同的折叠、禁用说明与派发规则。

signal order_requested(action: Dictionary)


func _text(parent: Container, caption: String, color := IronTheme.INK_SECONDARY, bold := false) -> Label:
	var line := IronTheme.make_label(caption, 12 if bold else 11, color, bold, true)
	parent.add_child(line)
	return line


func _button(parent: Container, caption: String, variant: String, button_name: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = caption
	button.tooltip_text = caption
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	IronTheme.style_button(button, variant, true)
	parent.add_child(button)
	return button


func _selector(parent: Container, node_name: String) -> OptionButton:
	var choice := OptionButton.new()
	choice.name = node_name
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	IronTheme.style_button(choice, "default", true)
	parent.add_child(choice)
	return choice


func _fold(parent: Container, caption: String, button_name: String, opened := false, on_toggle := Callable()) -> VBoxContainer:
	var toggle := _button(parent, "▸ " + caption, "steel", button_name)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.hide()
	parent.add_child(body)
	toggle.toggle_mode = true
	toggle.toggled.connect(func(open: bool) -> void:
		toggle.text = ("▾ " if open else "▸ ") + caption
		body.visible = open
		if on_toggle.is_valid(): on_toggle.call(open, body)
	)
	toggle.button_pressed = opened
	return body


func _command(button: Button, action: Dictionary, reason := "") -> void:
	if not reason.is_empty():
		button.disabled = true
		button.tooltip_text = reason
		return
	button.pressed.connect(order_requested.emit.bind(action))
