extends CanvasLayer

signal lobby_requested

var resume := Button.new()
var lobby := Button.new()
var exit_game := Button.new()
var title := Label.new()
var note := Label.new()
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var solo := true

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    layer = 20
    hide()
    var shade := ColorRect.new()
    shade.color = Color("050b17bb")
    add_child(shade)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var center := CenterContainer.new()
    shade.add_child(center)
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var panel := PanelContainer.new()
    panel.theme = get_parent().ui_theme
    var style := StyleBoxFlat.new()
    style.bg_color = Color("101c29")
    style.set_content_margin_all(28)
    style.set_corner_radius_all(10)
    style.border_width_top = 4
    style.border_color = Color("47ffbd")
    panel.add_theme_stylebox_override("panel",style)
    center.add_child(panel)
    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation",12)
    panel.add_child(stack)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size",32)
    title.modulate = Color("67ffce")
    stack.add_child(title)
    resume.text = "Вернуться в игру"
    lobby.text = "Вернуться в лобби"
    exit_game.text = "Выйти из игры"
    for button in [resume,lobby,exit_game]:
        button.custom_minimum_size = Vector2(360,52)
        button.add_theme_font_size_override("font_size",20)
        var normal := StyleBoxFlat.new()
        normal.set_corner_radius_all(6)
        normal.bg_color = Color("22374a")
        button.add_theme_stylebox_override("normal",normal)
        var selected := normal.duplicate() as StyleBoxFlat
        selected.bg_color = Color("315369")
        selected.set_border_width_all(2)
        selected.border_color = Color("47ffbd")
        button.add_theme_stylebox_override("hover",selected)
        button.add_theme_stylebox_override("focus",selected)
        stack.add_child(button)
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    note.add_theme_font_size_override("font_size",15)
    note.modulate = Color("b4ccda")
    stack.add_child(note)
    resume.pressed.connect(close)
    lobby.pressed.connect(func():
        close()
        lobby_requested.emit())
    exit_game.pressed.connect(func(): get_tree().quit())

func open(at_home: bool, online: bool) -> void:
    solo = not online
    lobby.disabled = at_home
    title.text = "ПАУЗА" if solo else "МЕНЮ"
    note.text = "Esc — вернуться в игру" if at_home else "Возврат в лобби завершит выезд"
    if online: note.text = "Сетевая игра продолжается\nВозврат в лобби отключит от сессии"
    previous_mouse = Input.mouse_mode
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if solo: get_tree().paused = true
    show()
    resume.grab_focus()

func close() -> void:
    hide()
    if solo: get_tree().paused = false
    Input.mouse_mode = previous_mouse

func _input(event: InputEvent) -> void:
    if not visible: return
    if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.physical_keycode==KEY_ESCAPE and event.pressed and not event.echo):
        get_viewport().set_input_as_handled()
        close()
