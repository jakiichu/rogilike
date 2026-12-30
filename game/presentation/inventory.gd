extends ColorRect

signal equipped(slot: int, variant: int)
signal depart
signal dismissed

const MINT := Color("71f1c7")
const MUTED := Color("a6bace")
const SKILL_TEXT := ["Круговой удар · 3 с","Землетрясение · 5 с","Мощный выстрел · 4 с","Разрывной болт · 6 с"]
const DETAILS := ["Рывок · откат 0,65 с","Длинный рывок · откат 1,8 с","100 урона в радиусе 7 м · 3 с","210 урона в радиусе 4 м · 5 с","Щит на 2 с · откат 8 с","Лечение на 40 ОЗ · откат 8 с"]
var cells: Array[Button] = []
var badges: Array[Label] = []
var go := Button.new()
var close_button := Button.new()
var subtitle: Label
var footer: Label
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var home := true
var desktop := false
var last_slot := 0
var axis_held := false

func box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = fill
    style.border_color = edge
    style.set_border_width_all(width)
    style.set_corner_radius_all(8)
    return style

func label(parent: Control, pos: Vector2, text: String, font: int, tint: Color) -> Label:
    var node := Label.new()
    node.position = pos
    node.text = text
    node.add_theme_font_size_override("font_size",font)
    node.add_theme_color_override("font_color",tint)
    node.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(node)
    return node

func button(node: Button, rect: Rect2, text: String) -> void:
    node.position = rect.position
    node.size = rect.size
    node.text = text
    node.add_theme_font_size_override("font_size",17)
    node.add_theme_stylebox_override("normal",box(Color("1d3043"),Color("33485b"),1))
    node.add_theme_stylebox_override("hover",box(Color("30495d"),Color("a7d7e1"),1))
    node.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,Color("ffcc63"),3))
    add_child(node)

func build(garage) -> void:
    hide()
    size = Vector2(1280,720)
    color = Color("050c16db")
    var panel := Panel.new()
    panel.position = Vector2(114,34)
    panel.size = Vector2(1052,652)
    panel.add_theme_stylebox_override("panel",box(Color("0e1b29"),Color("34465a"),1))
    add_child(panel)
    label(self,Vector2(152,58),"ИНВЕНТАРЬ",30,Color.WHITE)
    subtitle = label(self,Vector2(153,101),"",16,MUTED)
    button(close_button,Rect2(978,64,150,44),"Закрыть   ×")
    close_button.pressed.connect(func(): dismissed.emit())
    for slot in 5:
        var y := 145+slot*88
        var accent := Color(garage.COLORS[slot])
        var stripe := ColorRect.new()
        stripe.position = Vector2(152,y+11)
        stripe.size = Vector2(4,54)
        stripe.color = accent
        add_child(stripe)
        label(self,Vector2(172,y+11),"0%d" % (slot+1),14,MUTED)
        label(self,Vector2(172,y+34),garage.TITLES[slot],16,accent)
        for variant in 2:
            var id := slot*2+variant
            var cell := Button.new()
            button(cell,Rect2(344+variant*398,y,386,76),"")
            cells.append(cell)
            label(cell,Vector2(16,10),garage.ITEMS[slot][variant],19,Color.WHITE)
            var details: String = DETAILS[id] if slot<3 else garage.INFO[slot][variant]+"   /   "+SKILL_TEXT[id-6]
            label(cell,Vector2(16,42),details,15,MUTED)
            var badge := label(cell,Vector2(248,14),"",13,MINT)
            badge.size.x = 122
            badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
            badges.append(badge)
            cell.pressed.connect(choose.bind(id))
    footer = label(self,Vector2(152,611),"",16,MUTED)
    button(go,Rect2(836,598,292,56),"Начать выезд   →")
    go.add_theme_stylebox_override("normal",box(Color("166552"),MINT,1))
    go.pressed.connect(func(): depart.emit())
func open(garage) -> void:
    home = garage.home
    desktop = garage.arena.controller.desktop
    axis_held = false
    previous_mouse = Input.mouse_mode
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    show()
    go.visible = home
    subtitle.text = "Выбери предмет в каждой строке. Изменения применяются сразу." if home else "Выезд на паузе. Сменить комплект можно в гараже."
    footer.text = "Стрелки   /   Стик     Выбор       Enter   /   A     Надеть       Esc   /   B     Назад" if home else "Esc   /   B     Вернуться в бой"
    if desktop: footer.text = "Стик    Выбор       A    Надеть       B    Назад" if home else "B    Вернуться в бой"
    if garage.arena.controller.playstation:
        footer.text = footer.text.replace("/   A","/   ×").replace("/   B","/   ○")
    refresh(garage.frame)
    if home: cells[last_slot*2+garage.frame.variants[last_slot]].grab_focus()
    else: close_button.grab_focus()

func refresh(frame: Dictionary) -> void:
    for i in cells.size():
        var slot := i >> 1
        var locked: bool = i==9 and not frame.unlocked
        var worn: bool = frame.variants[slot]==i%2
        var held: bool = i>=6 and frame.gun==i-6
        var cell := cells[i]
        cell.disabled = locked or not home
        cell.add_theme_stylebox_override("normal",box(Color("123a38") if worn else Color("1d3043"),MINT if worn else Color("34485b"),1))
        cell.add_theme_stylebox_override("disabled",cell.get_theme_stylebox("normal"))
        badges[i].text = "В РУКАХ" if held else ("НАДЕТО" if worn else "")
        if worn and slot>=3 and not held: badges[i].text = "В КОМПЛЕКТЕ"
        if locked:
            badges[i].text = "УБЕЙ 3 РОБОТОВ"
            badges[i].add_theme_color_override("font_color",Color("ffbf72"))
        else: badges[i].add_theme_color_override("font_color",MINT)

func choose(id: int) -> void:
    if cells[id].disabled: return
    last_slot = id >> 1
    equipped.emit(last_slot,id%2)

func close() -> void:
    hide()
    Input.mouse_mode = previous_mouse

func move_focus(direction: Vector2i) -> void:
    if not home: return
    var focus := get_viewport().gui_get_focus_owner()
    var i := cells.find(focus)
    if i<0:
        if focus==go and direction.y<0: cells[8].grab_focus()
        elif focus==close_button and direction.y>0: cells[0].grab_focus()
        elif focus==null: cells[0].grab_focus()
        return
    var row := (i >> 1)+direction.y
    if row<0: close_button.grab_focus()
    elif row>4: go.grab_focus()
    else:
        var target := row*2+clampi(i%2+direction.x,0,1)
        if cells[target].disabled: target = row*2
        cells[target].grab_focus()

func command(event: InputEvent) -> bool:
    if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
        if absf(event.axis_value)<0.3: axis_held = false
        elif not axis_held and absf(event.axis_value)>0.65:
            axis_held = true
            move_focus((Vector2i.RIGHT if event.axis==JOY_AXIS_LEFT_X else Vector2i.DOWN)*signi(int(event.axis_value*10)))
        return true
    if not event.is_pressed(): return false
    if desktop and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
        dismissed.emit()
        return true
    var key := -1
    if event is InputEventKey:
        key = event.physical_keycode if event.physical_keycode else event.keycode
        if desktop and key in [KEY_SPACE,KEY_PAGEUP]: key = KEY_ESCAPE
    elif event is InputEventJoypadButton:
        key = {JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,
            JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,
            JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE}.get(event.button_index,-1)
    else: return false
    match key:
        KEY_LEFT,KEY_A: move_focus(Vector2i.LEFT)
        KEY_RIGHT,KEY_D: move_focus(Vector2i.RIGHT)
        KEY_UP,KEY_W: move_focus(Vector2i.UP)
        KEY_DOWN,KEY_S: move_focus(Vector2i.DOWN)
        KEY_I,KEY_ESCAPE:
            if not event.is_echo(): dismissed.emit()
        KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
            var focus := get_viewport().gui_get_focus_owner() as Button
            if focus and not focus.disabled and not event.is_echo(): focus.pressed.emit()
        _: return false
    return true
