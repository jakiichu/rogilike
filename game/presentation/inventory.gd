extends ColorRect

signal equipped(slot: int, variant: int)
signal random_depart
signal depart
signal dismissed

const MINT := Color("71f1c7")
const MUTED := Color("a6bace")
const SKILL_TEXT := ["Круговой удар · 3 с","Землетрясение · 5 с","Мощный выстрел · 4 с","Разрывной болт · 6 с"]
const DETAILS := ["Рывок · откат 0,65 с","Длинный рывок · откат 1,8 с","100 урона в радиусе 7 м · 3 с","210 урона в радиусе 4 м · 5 с","Щит на 2 с · откат 8 с","Лечение на 40 ОЗ · откат 8 с"]

const NAMES := ["Подкрадули","Штаны","Торс","Оружие","Головной убор"]
const DIR := ["←","↑","→","↓"]
const POTIONS := ["Живица","Ярость","Разгон","Энергетик"]
const EFFECTS := ["Восстанавливает 35 ОЗ","+30% к урону автоатак","+50% к темпу автоатак","+40% к скорости бега"]
const ART := ["boots","pants","chest","stick","gun","head","left","up","right","down","goblin","hammer","riveter"]
const WEAPONS := ["52 урона   /   3,2 м   /   2,3 удара в сек.","110 + взрыв   /   3,6 м   /   0,92 удара в сек.","35 урона   /   15 м   /   6,7 выстрела в сек.","110 урона   /   15 м   /   1 выстрел в сек."]
const PLAN_NAMES := ["","","Телескоп","Карусель","Цепной удар","Веер","Прошивка","Раскрутка"]
const PLAN_TEXT := ["","",
    "Удваивает дальность автоатаки. Можно бить из-за спин первой линии.",
    "Каждая третья автоатака задевает всех врагов в радиусе 6 м вокруг тебя.",
    "Удар перескакивает ещё на две цели. Работает вместе с очками.",
    "До двух дополнительных целей в секторе 60° получают по 63% урона.",
    "Выстрел пробивает строй врагов. Урон ×2, интервал между выстрелами ×1,5.",
    "Каждый выстрел сокращает интервал на 10%, до 40%. Без цели разгон пропадает."]
var slots: Array[Button] = []
var choices: Array[Button] = []
var icons := []
var images := []
var main := Control.new()
var picker := Control.new()
var talents := preload("res://presentation/talent_tree.gd").new()
var map_button: Button
var talent_button: Button
var close_button: Button
var go: Button
var back: Button
var title: Label
var summary: Label
const ARTIFACT_NAMES := ["Зубчатка","Клык","Хронометр","Порох","Турбина","Линза","Бронелист","Реактор"]
const RARITIES := ["Обычный","Необычный","Редкий","Легендарный"]
const TINTS := [Color("eef2f6"),Color("7bed97"),Color("71bdff"),Color("ffab50")]
var tiers: PackedByteArray
var artifacts: Array[Label] = []
var artifact_title: Label

var previous_mouse := Input.MOUSE_MODE_VISIBLE
var home := true
var desktop := false
var last_slot := 4
var weapon_name: Label
var axis_held := false
var garage
var state := {}

func artifact_effect(id: int, stacks: int) -> String:
    match id:
        0: return "+%d%% урона автоатак" % (10*stacks)
        1: return "+%d ОЗ за убийство" % (3*stacks)
        2: return "−%.1f с КД за убийство" % (0.2*stacks)
        3: return "Взрыв при гибели · %d" % (45*stacks)
        4: return "+%d%% к скорости бега" % (8*stacks)
        5: return "%d%% на двойной урон" % (15*stacks)
        6: return "−%d урона за удар" % (2*stacks)
        _: return "Взрыв при ударе · %d" % (25*stacks)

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

func button(parent: Control, rect: Rect2, text := "") -> Button:
    var node := Button.new()
    node.position = rect.position
    node.size = rect.size
    node.text = text
    node.add_theme_stylebox_override("normal",box(Color("1d2226"),Color("829496"),1))
    node.add_theme_stylebox_override("hover",box(Color("314547"),MINT,2))
    node.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,Color("ffcc63"),3))
    parent.add_child(node)
    return node

func picture(parent: Control, id: int, rect: Rect2) -> TextureRect:
    var icon := TextureRect.new()
    icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    icon.mouse_filter = MOUSE_FILTER_IGNORE
    icon.texture = images[id]
    icon.position = rect.position
    icon.size = rect.size
    parent.add_child(icon)
    return icon

func build(scene) -> void:
    garage = scene
    hide()
    size = Vector2(1280,720)
    color = Color("090e13ed")
    for item in ART:
        var img := Image.load_from_file("res://art/inventory/"+item+".png")
        images.append(ImageTexture.create_from_image(img))
    var panel := Panel.new()
    panel.position = Vector2(94,32)
    panel.size = Vector2(1092,656)
    panel.add_theme_stylebox_override("panel",box(Color("1e1e1e"),Color("687879"),1))
    add_child(panel)
    main.position = Vector2(94,32)
    add_child(main)
    picker.position = main.position
    add_child(picker)
    picture(main,10,Rect2(144,26,408,426))
    var rects := [Rect2(32,400,88,88),Rect2(32,275,88,88),Rect2(32,150,88,88),Rect2(578,26,228,128),Rect2(32,26,88,88),Rect2(582,358,85,58),Rect2(646,294,58,85),Rect2(684,358,85,58),Rect2(646,396,58,85)]
    for i in 9:
        var cell := button(main,rects[i])
        slots.append(cell)
        icons.append(picture(cell,i,Rect2(Vector2.ONE*4,cell.size-Vector2.ONE*8)))
        if i>=5:
            cell.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
        elif i==3:
            label(main,Vector2(578,165),"ОРУЖИЕ НА ВЫЕЗД",15,MUTED)
            weapon_name = label(main,Vector2(578,192),"",19,MINT)
        else:
            label(main,cell.position+Vector2(0,91),NAMES[i],15,MUTED)
        cell.pressed.connect(select_slot.bind(i))
        cell.focus_entered.connect(describe.bind(i))
        cell.mouse_entered.connect(describe.bind(i))
    label(main,Vector2(581,266),"ЗЕЛЬЯ    /    1 – 4",15,MUTED)
    artifact_title = label(main,Vector2(144,465),"",15,MINT)
    tiers = garage.sim.artifact_tiers()
    var order := range(tiers.size())
    order.sort_custom(func(a,b): return tiers[a]<tiers[b] or (tiers[a]==tiers[b] and a<b))
    artifacts.resize(tiers.size())
    for i in order.size():
        var cell := label(main,Vector2(144+(i%4)*167,493+int(i/4)*68),"",13,Color.WHITE)
        cell.size = Vector2(161,61)
        cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        artifacts[order[i]] = cell
    label(main,Vector2(838,27),"ИНВЕНТАРЬ",27,MINT)
    summary = label(main,Vector2(838,92),"",17,Color.WHITE)
    summary.size.x = 226
    summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title = label(picker,Vector2(32,24),"",25,MINT)
    back = button(picker,Rect2(32,564,230,54),"←   Назад")
    back.pressed.connect(back_out)
    close_button = button(self,Rect2(930,595,226,56),"Закрыть")
    close_button.pressed.connect(back_out)
    go = button(main,Rect2(836,497,226,46),"Заводской двор   →")
    go.add_theme_stylebox_override("normal",box(Color("166552"),MINT,1))
    go.pressed.connect(func(): depart.emit())
    map_button = button(main,Rect2(836,442,226,46),"Случайная карта   →")
    map_button.pressed.connect(func(): random_depart.emit())
    talent_button = button(main,Rect2(836,387,226,46),"Таланты")
    talent_button.pressed.connect(open_talents)
    talents.position = main.position
    add_child(talents)
    talents.build(self)
    picker.hide()

func open_talents() -> void:
    if not home: return
    picker.hide()
    main.hide()
    talents.open()

func art_index(slot: int,id: int) -> int:
    if slot>=5: return 6+id
    if slot==4: return 5
    if slot==3: return [3,11,4,12][id]
    return slot

func current(slot: int) -> int:
    if slot<3: return state.variants[slot]
    if slot==3: return state.gun
    if slot==4: return state.head
    return state.belt[slot-5]

func item(slot: int,id: int) -> String:
    if slot==4: return ["Очки механика","Без очков"][id]
    if slot>=5: return POTIONS[id]
    return garage.ITEMS[slot][id]

func detail(slot: int,id: int) -> String:
    if slot<3: return DETAILS[slot*2+id]
    if slot==4: return ["Пассивно добавляют один рикошет к автоатаке.","Без рикошетов"][id]
    if slot>=5: return EFFECTS[id]+(" на 5 с" if id else "")+"   /   Откат 15 с"
    return WEAPONS[id]+"\n"+SKILL_TEXT[id]

func describe(slot: int) -> void:
    if state.is_empty(): return
    var id := current(slot)
    var tag: String = NAMES[slot] if slot<5 else "Зелье   "+DIR[slot-5]
    summary.text = tag.to_upper()+"\n\n"+item(slot,id)+"\n\n"+detail(slot,id)
    if slot>=5 and state.potion_cd[id]>0: summary.text += "\n\nГотово через %.1f с" % state.potion_cd[id]
    if slot==3 and state.blueprint>1:
        summary.text += "\n\n"+PLAN_NAMES[state.blueprint]+"\n"+PLAN_TEXT[state.blueprint]
    elif not home: summary.text += "\n\nБой на паузе. Смена в гараже."

func open(scene) -> void:
    home = scene.home
    desktop = scene.arena.controller.desktop
    axis_held = false
    previous_mouse = Input.mouse_mode
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    show()
    picker.hide()
    main.show()
    talents.hide()
    talent_button.visible = home
    map_button.visible = home
    go.visible = home
    refresh(scene.frame)
    slots[last_slot].grab_focus()
    describe(last_slot)
    if state.has("plans") and state.hp>0: open_plans()

func refresh(frame: Dictionary) -> void:
    state = frame
    weapon_name.text = item(3,state.gun)
    if state.blueprint>1: weapon_name.text += "\n"+PLAN_NAMES[state.blueprint]
    talent_button.text = "Таланты    •    %d очк." % garage.sim.talents().free
    for i in 9:
        var id := current(i)
        icons[i].texture = images[art_index(i,id)]
        icons[i].visible = i!=4 or id==0
        if i<5:
            slots[i].text = "Пусто" if i==4 and id else ""
            icons[i].modulate = Color("ffc47a") if id and i<3 else Color.WHITE
            slots[i].tooltip_text = item(i,id)
        else:
            slots[i].tooltip_text = DIR[i-5]+"  "+POTIONS[id]
    artifact_title.text = "АРТЕФАКТЫ  /  СУНДУКИ И СИРЕНЫ  •  ДО КОНЦА ВЫЕЗДА" if home else "АРТЕФАКТЫ  /  МОНЕТЫ   %d   •   ЯРКАЯ РАМКА — В БИЛДЕ" % frame.coins
    if not home and (frame.complete or frame.hp<=0): artifact_title.text = "АРТЕФАКТЫ  /  ИТОГ ВЫЕЗДА"
    for i in tiers.size():
        var stacks: int = frame.artifacts[i]
        var tint := TINTS[tiers[i]] as Color
        var cell := artifacts[i]
        cell.text = RARITIES[tiers[i]]+"\n"+ARTIFACT_NAMES[i]+"   %d / 3" % stacks+"\n"+artifact_effect(i,maxi(1,stacks))
        cell.add_theme_color_override("font_color",tint if stacks else tint.lerp(Color("87939e"),0.55))
        cell.add_theme_stylebox_override("normal",box(Color("10151b").lerp(tint,0.12) if stacks else Color("161c22"),tint if stacks else Color("36434b"),2 if stacks else 1))

func select_slot(slot: int) -> void:
    last_slot = slot
    describe(slot)
    if not home:
        if slot==3 and state.has("plans") and state.hp>0: open_plans()
        return
    reset_picker()
    build_equipment(slot)

func reset_picker() -> void:
    main.hide()
    picker.show()
    for old in choices:
        picker.remove_child(old)
        old.queue_free()
    choices.clear()

func open_plans() -> void:
    reset_picker()
    title.text = "КОНТРАБАНДНЫЙ ЧЕРТЁЖ    /    "+item(3,state.gun).to_upper()
    for i in state.plans.size():
        var id: int = state.plans[i]
        var cell := button(picker,Rect2(32,84+i*137,1028,123))
        choices.append(cell)
        label(cell,Vector2(26,38),"0%d" % (i+1),32,MINT)
        label(cell,Vector2(108,20),PLAN_NAMES[id],23,Color.WHITE)
        label(cell,Vector2(108,65),PLAN_TEXT[id],17,MUTED)
        cell.pressed.connect(install_plan.bind(i))
    label(choices[2],Vector2(0,142),"Одна переделка до конца выезда. Навык оружия сохранится. Можно выбрать позже.",16,MINT)
    choices[0].grab_focus()

func install_plan(i: int) -> void:
    if not garage.sim.choose_blueprint(i): return
    state.blueprint = state.plans[i]
    state.erase("plans")
    last_slot = 3
    refresh(state)
    back_out()
    garage.render()

func build_equipment(slot: int) -> void:
    title.text = "Выбор   /   "+(NAMES[slot] if slot<5 else "Зелье на "+DIR[slot-5])
    for id in (4 if slot==3 or slot>=5 else 2):
        var cell := button(picker,Rect2(32,81+id*115,1028,103))
        choices.append(cell)
        picture(cell,art_index(slot,id),Rect2(6,5,243,93)).visible = slot!=4 or id==0
        var name_text := item(slot,id)
        if slot==3: name_text += "   ·   "+("Ближний бой" if id<2 else "Дальний бой")
        label(cell,Vector2(270,9),name_text,21,Color.WHITE)
        label(cell,Vector2(270,41),detail(slot,id),16,MUTED)
        var status := "В комплекте" if id==current(slot) else "Выбрать"
        if slot>=5: status = "Сейчас   "+DIR[state.belt.find(id)]
        if slot==3 and id==3 and not state.unlocked:
            cell.disabled = true
            status = "Убей 3 роботов"
        label(cell,Vector2(850,35),status,17,Color("ffbc65") if cell.disabled else MINT)
        cell.pressed.connect(choose.bind(id))
    choices[current(slot)].grab_focus()

func choose(id: int) -> void:
    if choices[id].disabled: return
    equipped.emit(last_slot,id)
    back_out()

func back_out() -> void:
    if talents.visible:
        talents.hide()
        main.show()
        refresh(garage.frame)
        talent_button.grab_focus()
        return
    if not picker.visible:
        dismissed.emit()
        return
    picker.hide()
    main.show()
    slots[last_slot].grab_focus()
    describe(last_slot)

func close() -> void:
    hide()
    Input.mouse_mode = previous_mouse

func move_focus(direction: Vector2i) -> void:
    var source := get_viewport().gui_get_focus_owner()
    if not source:
        if talents.visible: talents.nodes[0].grab_focus()
        elif picker.visible: back.grab_focus()
        else: slots[last_slot].grab_focus()
        return
    var nodes := choices.duplicate() if picker.visible else slots.duplicate()
    if talents.visible: nodes = talents.navigation.duplicate()
    elif picker.visible: nodes.append(back)
    elif home: nodes.append_array([talent_button,map_button,go])
    nodes.append(close_button)
    var score := INF
    var best: Button
    for node in nodes:
        if node.disabled: continue
        var delta: Vector2 = node.get_global_rect().get_center()-source.get_global_rect().get_center()
        var along := delta.dot(Vector2(direction))
        if along<1: continue
        var cost := along+absf(delta.cross(Vector2(direction)))*2
        if cost<score:
            best = node
            score = cost
    if best: best.grab_focus()
func command(event: InputEvent) -> bool:
    if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
        if absf(event.axis_value)<0.3: axis_held = false
        elif not axis_held and absf(event.axis_value)>0.65:
            axis_held = true
            move_focus((Vector2i.RIGHT if event.axis==JOY_AXIS_LEFT_X else Vector2i.DOWN)*signi(int(event.axis_value*10)))
        return true
    if not event.is_pressed(): return false
    if desktop and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
        back_out()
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
        KEY_T:
            if home and not talents.visible: open_talents()
        KEY_LEFT,KEY_A: move_focus(Vector2i.LEFT)
        KEY_RIGHT,KEY_D: move_focus(Vector2i.RIGHT)
        KEY_UP,KEY_W: move_focus(Vector2i.UP)
        KEY_DOWN,KEY_S: move_focus(Vector2i.DOWN)
        KEY_I,KEY_ESCAPE:
            if not event.is_echo(): back_out()
        KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
            var focus := get_viewport().gui_get_focus_owner() as Button
            if focus and not focus.disabled and not event.is_echo(): focus.pressed.emit()
        _: return false
    return true
