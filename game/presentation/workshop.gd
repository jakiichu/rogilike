extends CanvasLayer

signal depart(hard: bool)
signal closed
signal continued
var packing := false
var title := Label.new()
var side := Label.new()
var floor_title := Label.new()
var summary := Label.new()
var gun: Button
var elevator: Button
const NAMES := ["Пусто","Пружина","Порох","Боёк","Мотор","Расширитель"]
const GOLD := Color("ffc35e")
const MINT := Color("66f5ce")
const MUTED := Color("afc2d0")
var run: Workshop
var slots: Array[Button] = []
var routes: Array[Button] = []
var selected := -1
var pending := false
var preview := Label.new()
var note := Label.new()
var hint := Label.new()
var items := PackedInt32Array()

func part(id: int) -> String:
    if id == 0: return "Пусто"
    return NAMES[1+(id-1)%5]+("  II" if id>5 else "  I")

func box(bg: Color, stroke: Color) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = bg
    s.border_color = stroke
    s.set_border_width_all(2)
    s.set_corner_radius_all(8)
    s.content_margin_left = 16
    return s

func text_at(label: Label, x: int, y: int, value: String, font := 18, color := MUTED) -> void:
    label.text = value
    label.position = Vector2(x,y)
    label.add_theme_font_size_override("font_size",font)
    label.add_theme_color_override("font_color",color)
    add_child(label)

func button(x: int,y: int,w: int,h: int) -> Button:
    var b := Button.new()
    b.position = Vector2(x,y)
    b.size = Vector2(w,h)
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.add_theme_font_size_override("font_size",17)
    b.add_theme_stylebox_override("normal",box(Color("172936"),Color("314757")))
    b.add_theme_stylebox_override("focus",box(Color("193d45"),MINT))
    b.add_theme_stylebox_override("hover",box(Color("22414e"),MINT))
    b.mouse_entered.connect(b.grab_focus)
    add_child(b)
    return b

func _ready() -> void:
    layer = 10
    var shade := ColorRect.new()
    shade.color = Color("091421fa")
    shade.size = Vector2(1280,720)
    add_child(shade)
    text_at(title,46,22,"",29,MINT)
    text_at(note,46,68,"",17)
    text_at(Label.new(),46,106,"ОРУЖИЕ",16,GOLD)
    text_at(Label.new(),406,106,"МОДИФИКАЦИЯ КОРПУСА",16,GOLD)
    gun = button(46,132,346,52)
    gun.pressed.connect(toggle_gun)
    gun.focus_entered.connect(inspect.bind(-1))
    text_at(Label.new(),46,200,"ПРИМОЧКИ   /   ЭФФЕКТЫ ПОПАДАНИЯ",16,GOLD)
    text_at(preview,46,282,"",16,MINT)
    text_at(Label.new(),46,350,"ТРИ КАРМАНА   /   ЕДУТ С ТОБОЙ",16,GOLD)
    text_at(floor_title,46,458,"ОСТАНЕТСЯ НА ЭТАЖЕ   /   ПРОПАДЁТ",16,Color("ff9880"))
    for i in 10:
        var b: Button
        if i<3: b = button(46+i*240,226,226,50)
        elif i==3: b = button(406,132,346,52)
        elif i<7: b = button(46+(i-4)*240,377,226,52)
        else: b = button(46+(i-7)*240,486,226,52)
        slots.append(b)
        b.pressed.connect(choose.bind(i))
        b.focus_entered.connect(inspect.bind(i))
    text_at(side,792,106,"",16,GOLD)
    for i in 2:
        var b := button(792,132+i*210,444,196)
        var r := run.rules(i==1)
        var pool := []
        for id in r.pool: pool.append(NAMES[id])
        b.text = ("СВАЛКА     ★★☆☆☆" if i==0 else "ЛИТЕЙНАЯ     ★★★★★")
        b.text += "\n\n"+" · ".join(pool.slice(0,3))+"\n"+" · ".join(pool.slice(3))
        b.text += "\nРанг II   %d%%    /    Доп. деталь   %d%%" % [r.elite,r.extra]
        b.text += "\n\nРоботы по этажам    %d → %d → %d" % [r.floors[0],r.floors[1],r.floors[2]]
        b.pressed.connect(travel.bind(i))
        b.focus_entered.connect(inspect.bind(-1))
        routes.append(b)
    text_at(summary,792,142,"",18)
    summary.size.x = 444
    summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    elevator = button(792,476,444,62)
    elevator.pressed.connect(lift)
    elevator.focus_entered.connect(inspect.bind(-1))
    text_at(hint,46,576,"",18)
    text_at(Label.new(),46,651,"Стрелки / крестовина    Выбор         Enter / A    Подтвердить         Esc / B    Назад         Можно играть мышью",16)
    hide()

func stats(s: Dictionary) -> String:
    if s.melee:
        return "Удар %d   •   %.1f м   •   %.2f с   •   Отскоки %d   •   По площади %d / %.1f м" % [s.damage,s.reach,s.period,s.bounces,s.blast,s.radius]
    return "%d × %d   •   Цикл %.2f с   •   Отскоки %d   •   Взрыв %d / %.1f м" % [s.damage,s.burst,s.period,s.bounces,s.blast,s.radius]

func gun_name() -> String:
    return {"stick":"Палка","hammer":"Кувалда","ratchet":"Трещотка","riveter":"Заклёпочник"}[run.preview(-1,-1).kind]

func toggle_gun() -> void:
    if selected<0 and run.cycle_weapon():
        refresh()

func names(first: int, end: int) -> String:
    var parts := []
    for i in range(first,end):
        if items[i]: parts.append(part(items[i]))
    return " · ".join(parts) if parts else "нет"

func refresh() -> void:
    items = run.inventory()
    var mode := {"stick":"быстрый удар","hammer":"удар по площади","ratchet":"очередь","riveter":"одиночный"}
    gun.text = gun_name()+"   /   "+mode[run.preview(-1,-1).kind]
    gun.disabled = packing
    gun.mouse_filter = Control.MOUSE_FILTER_IGNORE if packing else Control.MOUSE_FILTER_STOP
    floor_title.visible = packing
    elevator.visible = packing
    summary.visible = packing
    for b in routes: b.visible = not packing
    for i in slots.size():
        var b := slots[i]
        b.visible = i<items.size()
        if not b.visible: continue
        b.text = ("▶   " if i==selected else "")+part(items[i])
        if i==2 and not run.third_socket(): b.text = "Нужен расширитель"
        b.add_theme_color_override("font_color",GOLD if items[i]>5 else Color.WHITE)
    side.text = "ЕДЕТ С ТОБОЙ" if packing else "ВЫБЕРИ МАРШРУТ"
    if packing:
        summary.text = gun_name()+"   /   "+part(items[3])+"\n"+names(0,3)+"\n\nКарманы"
        for i in range(4,7): summary.text += "\n%d    %s" % [i-3,part(items[i])]
        summary.text += "\n\nПропадёт при отъезде\n"+names(7,10)
    inspect(-1)

func open(message: String) -> void:
    packing = false
    title.text = "МАСТЕРСКАЯ"
    display(message,4)

func pack() -> void:
    packing = true
    title.text = "ЛИФТ   /   ЭТАЖ %d ИЗ 3" % (run.floor_index()+1)
    display("Оружие едет целиком. Выбери находку в нижнем ряду и положи её в карман вручную.",7)

func display(message: String, focus: int) -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    selected = -1
    note.text = message
    show()
    refresh()
    slots[focus].grab_focus()
    inspect(focus)

func inspect(i: int) -> void:
    pending = false
    if packing:
        elevator.text = "В мастерскую" if run.floor_index()==2 else "На этаж %d" % (run.floor_index()+2)
    preview.text = stats(run.preview(-1,-1))
    hint.text = "Нажми на оружие, чтобы сменить его. Выбери деталь и место для неё."
    if packing: hint.text = "При обмене старая деталь остаётся на этаже. Проверь список перед отъездом."
    if selected>=0:
        hint.text = "Выбрано   "+part(items[selected])+"    •    Выбери место. Занятые места поменяются содержимым."
        if i<0 or i==selected: return
        if run.valid(selected,i):
            preview.text += "\nПосле   "+stats(run.preview(selected,i))
        elif (selected>=7 and i<4) or (selected<4 and i>=7 and items[i]):
            hint.text = "Сначала положи находку в карман."
        elif i==2 and not run.third_socket():
            hint.text = "Для третьей примочки нужен расширитель корпуса."
        elif (i==3 or selected==3) and items[2]:
            hint.text = "Перед снятием расширителя освободи третье гнездо."
        else: hint.text = "Несовместимые места. Для примочек и модификаций корпуса нужны разные гнёзда."
    elif i>=0 and items[i]!=0:
        var effect := run.part_effect(i)
        var info := ["Отскоки +%d" % effect.bounces,"Урон по площади +%d" % effect.blast,"Прямой урон +%d" % effect.damage,"−%.2f с между атаками" % effect.seconds,"Третье гнездо"+(" и −%.2f с между атаками" % effect.seconds if effect.seconds else "")]
        hint.text = info[(items[i]-1)%5]+("    •    Выбери карман" if i>=7 else "    •    Выбери деталь и место для неё")

func choose(i: int) -> void:
    if selected<0:
        if items[i]==0: return
        selected = i
        refresh()
        var dest := i
        var targets := range(4,7) if i<4 or i>=7 else range(4)
        if packing: targets.append_array(range(7,10))
        for k in targets:
            if run.valid(i,k):
                if dest==i: dest=k
                if not items[k] and (k<7 or dest>=7 or dest==i):
                    dest=k
                    break
        slots[dest].grab_focus()
        inspect(dest)
    else:
        if i!=selected and not run.exchange(selected,i):
            inspect(i)
            return
        selected = -1
        refresh()
        slots[i].grab_focus()
        inspect(i)

func travel(i: int) -> void:
    if selected>=0:
        hint.text = "Сначала заверши перестановку или нажми Esc / B."
        return
    if run.depart(i==1):
        hide()
        depart.emit(i==1)

func lift() -> void:
    if selected>=0:
        hint.text = "Сначала заверши перестановку или нажми Esc / B."
        return
    if not pending and (items[7] or items[8] or items[9]):
        pending=true
        elevator.text = "Подтвердить отъезд"
        hint.text = "Пропадёт   "+names(7,10)+"    •    Нажми ещё раз для отъезда."
        return
    if run.ascend():
        hide()
        continued.emit()

func _input(event: InputEvent) -> void:
    if not visible: return
    var pad := -1
    if event is InputEventJoypadButton and event.pressed:
        pad = event.button_index
    if pad==JOY_BUTTON_A or event.is_action_pressed("ui_accept"):
        get_viewport().set_input_as_handled()
        var focused := get_viewport().gui_get_focus_owner()
        if focused is Button: focused.pressed.emit()
        return
    var delta := Vector2.ZERO
    if pad==JOY_BUTTON_DPAD_RIGHT or event.is_action_pressed("ui_right"): delta=Vector2.RIGHT
    if pad==JOY_BUTTON_DPAD_LEFT or event.is_action_pressed("ui_left"): delta=Vector2.LEFT
    if pad==JOY_BUTTON_DPAD_UP or event.is_action_pressed("ui_up"): delta=Vector2.UP
    if pad==JOY_BUTTON_DPAD_DOWN or event.is_action_pressed("ui_down"): delta=Vector2.DOWN
    if delta!=Vector2.ZERO:
        get_viewport().set_input_as_handled()
        var focused := get_viewport().gui_get_focus_owner()
        if not focused:
            slots[4].grab_focus()
            return
        var distance := INF
        var candidate := focused
        for button in slots+routes+[gun,elevator]:
            if not button.visible or button.disabled: continue
            var offset: Vector2 = button.get_rect().get_center()-focused.get_rect().get_center()
            var forward := delta.dot(offset)
            var across := absf(delta.cross(offset))
            if forward<=0 or across>forward*1.6: continue
            var score := forward+across*1.5
            if score<distance:
                distance=score
                candidate=button
        candidate.grab_focus()
        return
    if pad==JOY_BUTTON_B or event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        if selected>=0 or pending:
            selected=-1
            refresh()
        elif packing:
            elevator.grab_focus()
        else:
            hide()
            closed.emit()
