extends PanelContainer

var heading := Label.new()
var xp := ProgressBar.new()
var build := Label.new()
var choices := Label.new()
var compact := false
var wheel_index := -1
var earned := 0

func _ready() -> void:
    position = Vector2(876,18)
    custom_minimum_size.x = 386
    var style := StyleBoxFlat.new()
    style.bg_color = Color("0b1826ef")
    style.set_content_margin_all(14)
    style.set_corner_radius_all(7)
    add_theme_stylebox_override("panel",style)
    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation",7)
    add_child(stack)
    for node in [heading,xp,build,choices]: stack.add_child(node)
    heading.add_theme_font_size_override("font_size",18)
    heading.modulate = Color("74ffdb")
    xp.show_percentage = false
    xp.custom_minimum_size.y = 7
    var fill := StyleBoxFlat.new()
    fill.bg_color = Color("4ae0bd")
    xp.add_theme_stylebox_override("fill",fill)
    build.add_theme_font_size_override("font_size",15)
    build.modulate = Color("c9dbe6")
    choices.modulate = Color("ffce79")
    choices.add_theme_constant_override("line_spacing",5)
    hide()

func reset() -> void:
    wheel_index = -1
    earned = 0
    compact = false
    hide()

func render(frame: Dictionary) -> void:
    show()
    var perks: Dictionary = frame.perks
    var pending: int = frame.level-1-perks.spent
    if frame.level>earned:
        compact = false
        earned = frame.level
    heading.text = "УР. %d      %d / %d ОПЫТА" % [frame.level,frame.xp,frame.threshold]
    if pending: heading.text += "      •   Очки  %d" % pending
    xp.max_value = frame.threshold
    xp.value = frame.xp
    build.text = "Урон +%d%%    •    ОЗ %d    •    Рывок %.2f с" % [20*perks.power,perks.max_hp,perks.cooldown]
    choices.visible = pending>0 and frame.hp>0
    if compact:
        choices.text = "Tab / ↓    Открыть улучшения"
    else:
        choices.text = "Q  /  ←     +20% к урону оружия\nE   /  ↑      +25 к запасу ОЗ и лечение\nF   /  →     +25% к восстановлению рывка\nTab / ↓     Отложить"
        if wheel_index>=0:
            var lines := choices.text.split("\n")
            lines[wheel_index] = "▶ "+lines[wheel_index]
            choices.text = "\n".join(lines)
    reset_size()

func command(event: InputEvent, frame: Dictionary, steam_desktop := false) -> int:
    if frame.is_empty() or not choices.visible or not event.is_pressed() or event.is_echo(): return -1
    if steam_desktop and event is InputEventMouseButton and not compact:
        if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            var step := 1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
            wheel_index = posmod(wheel_index+step,3) if wheel_index>=0 else 0
            get_viewport().set_input_as_handled()
            render(frame)
        elif event.button_index==MOUSE_BUTTON_MIDDLE and wheel_index>=0:
            return wheel_index
    var key := -1
    if event is InputEventKey: key = [KEY_Q,KEY_E,KEY_F,KEY_TAB].find(event.physical_keycode)
    if event is InputEventJoypadButton:
        key = [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN].find(event.button_index)
    if key==3:
        compact = not compact
        render(frame)
        return -1
    return -1 if compact else key
