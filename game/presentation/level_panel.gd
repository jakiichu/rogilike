extends PanelContainer

var heading := Label.new()
var xp := ProgressBar.new()
var build := Label.new()
var choices := Label.new()
var compact := false
var wheel_index := -1
var earned := 0
var controller
var protect_until := 0
var station_until := 0

func grip_layout() -> bool:
    return controller != null and controller.enabled and not controller.desktop

func shortcuts() -> Array:
    if grip_layout(): return ["Q / ←   ","E / ↑    ","F / →   "]
    if controller != null and controller.playstation: return ["□ / Q   ","△ / E   ","× / F   "]
    return ["X / Q   ","Y / E   ","A / F   "]

func pad_hint() -> String:
    if grip_layout(): return "\nB  Листать     Y  Выбрать"
    return "\n← ↑ →   Дублируют выбор"

const PARTS := ["—","Пружина","Порох","Боёк","Мотор","Расширитель"]
const EFFECTS := ["—","Пружина · рикошет","Порох · взрыв +10","Боёк · урон +6","Мотор · цикл −0,12 с","Расширитель · гнездо +1"]
var site := 0
var revision := -1
var selected := -1

func order(choice: int, perks: Dictionary) -> Array:
    var slots: PackedByteArray = perks.slots
    var target := 0
    if site==2:
        if selected>=0:
            target = choice
            choice = selected
            selected = -1
        else:
            var part := slots[6+choice]
            if not part:
                selected = choice
                wheel_index = -1
                return []
            if part>=4:
                target = 3
            else:
                var count := 3 if slots[5]==5 else 2
                target = slots.slice(2,2+count).find(0)
                if target<0:
                    selected = choice
                    wheel_index = -1
                    return []
    return [revision,site,choice,target]

func options(slots: PackedByteArray) -> String:
    var labels := shortcuts()
    var guns := ["Кувалда · 110 + удар по площади","Трещотка · очередь 3 × 35","Заклёпочник · выстрел 110"]
    for i in 3:
        if site==1: labels[i] += guns[i]
        elif selected>=0:
            var verb := "Заменить " if slots[6+selected] else "Снять "
            labels[i] += verb + PARTS[slots[2+i]] if slots[2+i] else "—"
        elif site==2:
            var part := slots[6+i]
            if not part:
                labels[i] += "Снять примочку"
                continue
            labels[i] += EFFECTS[part] if part!=4 or not slots[4] else "Мотор · занято 3-е гнездо"
        else: labels[i] += "Оставить " + PARTS[slots[6+i]]
    if wheel_index>=0: labels[wheel_index] = "▶ "+labels[wheel_index]
    return "\n".join(labels)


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
    protect_until = 0
    station_until = 0
    wheel_index = -1
    site = 0
    revision = -1
    selected = -1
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
    var here: int = perks.slots[1] if perks.has("slots") else 0
    if here!=site or revision!=perks.get("revision",-1):
        site = here
        revision = perks.get("revision",-1)
        selected = -1
        wheel_index = -1
    if frame.hp>0 and (site or (pending and not compact)):
        if grip_layout() and wheel_index<0: wheel_index = 0
        protect_until = Time.get_ticks_msec()+650
        if site: station_until = Time.get_ticks_msec()+250
    if perks.has("slots"):
        var s: PackedByteArray = perks.slots
        build.text += "\nУдары   %s / %s" % [PARTS[s[2]],PARTS[s[3]]]
        if s[5]==5: build.text += " / "+PARTS[s[4]]
        build.text += "\nКорпус   "+PARTS[s[5]]
        build.text += "\nКарманы   %s / %s / %s" % [PARTS[s[6]],PARTS[s[7]],PARTS[s[8]]]
        if site and frame.hp>0:
            choices.show()
            var title := "ЯЩИК · выбрать основу"
            if site==2: title = "ВЕРСТАК · установить из кармана" if selected<0 else "Вернуть в карман   ·   ↓ отмена"
            elif site>2: title = "Взять " + EFFECTS[s[site+6]]
            choices.text = title+"\n"+options(s)+pad_hint()
            reset_size()
            return
    choices.visible = pending>0 and frame.hp>0
    if compact:
        choices.text = "Tab / ↓    Открыть улучшения"
    else:
        var lines := shortcuts()
        lines[0] += "+20% к урону оружия"
        lines[1] += "+25 к запасу ОЗ и лечение"
        lines[2] += "+25% к восстановлению рывка"
        if wheel_index>=0: lines[wheel_index] = "▶ "+lines[wheel_index]
        choices.text = "\n".join(lines)+pad_hint()+"\nTab / ↓     Отложить"
    reset_size()

func command(event: InputEvent, frame: Dictionary) -> int:
    if frame.is_empty() or not event.is_pressed() or event.is_echo(): return -1
    var steam_desktop: bool = controller != null and controller.desktop
    var face := -1
    if event is InputEventJoypadButton:
        face = [JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A].find(event.button_index)
        if grip_layout() and face!=1: face = -1
    elif steam_desktop and event is InputEventKey:
        var code: int = event.physical_keycode if event.physical_keycode else event.keycode
        face = [KEY_PAGEUP,KEY_PAGEDOWN,KEY_ENTER].find(code)
    # A late press just outside a station must not reset the fight or open the workshop.
    var cycle: bool = grip_layout() and event is InputEventJoypadButton and event.button_index==JOY_BUTTON_B
    if not site and (face>=0 or cycle) and Time.get_ticks_msec()<station_until:
        get_viewport().set_input_as_handled()
        return -1
    if not choices.visible or (compact and not site):
        if (face>=0 or cycle) and Time.get_ticks_msec()<protect_until:
            get_viewport().set_input_as_handled()
        if not choices.visible: return -1
    elif cycle:
        wheel_index = (wheel_index+1)%3
        get_viewport().set_input_as_handled()
        render(frame)
        return -1
    elif face>=0:
        return maxi(0,wheel_index) if grip_layout() else face
    if steam_desktop and event is InputEventMouseButton and (site or not compact):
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
        if site: selected = -1
        else: compact = not compact
        render(frame)
        return -1
    return -1 if compact and not site else key
