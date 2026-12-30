extends Control

const BRANCHES := ["ЖИВУЧЕСТЬ","ДВИЖЕНИЕ","ОРУЖИЕ"]
const COLORS := ["ff9279","63d7ff","ffcb67"]
const NAMES := ["Железное пузо","Бронепластины","Санитар","Спринтер","Пружины","Турбина","Оружейник","Громила","Стрелок"]
const EFFECTS := ["+20 к запасу ОЗ","−5 входящего\nурона за удар","+15 ОЗ аптечкой","+10% к скорости бега","−20% к КД рывка","+25% к длине\nрывка","+10% к урону автоатак","+20% к урону\nмилишки","+20% к урону\nрайфла"]
var nodes: Array[Button] = []
var navigation: Array[Button] = []
var count: Label
var hint: Label
var note: Label
var refund: Button
var parent_ui
var confirming := false
var profile := {}

func build(ui) -> void:
    parent_ui = ui
    hide()
    ui.label(self,Vector2(32,23),"ДРЕВО ТАЛАНТОВ",28,ui.MINT)
    count = ui.label(self,Vector2(735,27),"",21,Color.WHITE)
    hint = ui.label(self,Vector2(32,75),"",17,ui.MUTED)
    for branch in 3:
        var x := 31+branch*350
        ui.label(self,Vector2(x,130),BRANCHES[branch],18,Color(COLORS[branch]))
        for side in 3:
            var id := branch*3+side
            var rect := Rect2(x,169,330,100) if not side else Rect2(x+(side-1)*171,335,159,134)
            var cell: Button = ui.button(self,rect)
            cell.add_theme_font_size_override("font_size",15)
            nodes.append(cell)
            navigation.append(cell)
            cell.pressed.connect(learn.bind(id))
            cell.focus_entered.connect(explain.bind(id))
            cell.mouse_entered.connect(explain.bind(id))
    note = ui.label(self,Vector2(32,501),"",17,Color.WHITE)
    var back: Button = ui.button(self,Rect2(32,563,220,56),"←   Инвентарь")
    back.pressed.connect(ui.back_out)
    refund = ui.button(self,Rect2(405,563,282,56),"Вернуть все очки")
    refund.pressed.connect(reset_points)
    navigation.append_array([back,refund])

func _draw() -> void:
    for branch in 3:
        var x := 196+branch*350
        var color := Color(COLORS[branch]) if known(branch*3) else Color("506071")
        draw_line(Vector2(x,269),Vector2(x,301),color,3)
        for side in [-1,1]:
            draw_polyline(PackedVector2Array([Vector2(x,301),Vector2(x+side*86,301),Vector2(x+side*86,335)]),color,3)

func known(id: int) -> bool:
    return bool(profile.get("mask",0)&(1<<id))

func open() -> void:
    show()
    refresh()
    nodes[0].grab_focus()
    explain(0)

func refresh() -> void:
    profile = parent_ui.garage.sim.talents()
    confirming = false
    refund.text = "Вернуть все очки"
    hint.text = "Все 9 очков получены. Можно бесплатно перераспределить их в гараже." if profile.total==9 else "Один талант стоит одно очко. По очку за 6, 16 и 32 убийства за выезд."
    count.text = "Очки   %d     •     Изучено   %d / 9" % [profile.free,profile.total-profile.free]
    for id in 9:
        var root := id-id%3
        var owned := known(id)
        var locked := id!=root and not known(root)
        var tint := Color(COLORS[int(id/3)])
        var status := "Изучено" if owned else ("Закрыто" if locked else "1 очко")
        var cell := nodes[id]
        cell.text = NAMES[id]+"\n"+EFFECTS[id]+"\n"+status
        cell.add_theme_color_override("font_color",tint if owned else (Color("95a5b6") if locked else Color.WHITE))
        cell.add_theme_stylebox_override("normal",parent_ui.box(Color("20313b") if not locked else Color("171f28"),tint if owned else Color("465563"),2 if owned else 1))
    queue_redraw()

func explain(id: int) -> void:
    var root := id-id%3
    if not parent_ui.garage.saved:
        note.text = "Не удалось сохранить профиль. Проверь доступ к папке сохранений."
    elif known(id): note.text = "Талант уже действует. Сброс возвращает все потраченные очки."
    elif id!=root and not known(root): note.text = "Сначала изучи «%s»." % NAMES[root]
    elif profile.free==0: note.text = "Нет свободных очков. Уничтожай роботов в выезде или верни потраченные очки."
    else: note.text = "Выбери «%s», чтобы потратить 1 очко. Оба ответвления можно изучить." % NAMES[id]

func learn(id: int) -> void:
    parent_ui.garage.learn(id)
    refresh()
    explain(id)

func reset_points() -> void:
    if profile.mask==0:
        note.text = "Все очки уже свободны."
        return
    if not confirming:
        confirming = true
        refund.text = "Подтвердить сброс"
        note.text = "Вернуть %d очк. и снять все таланты? Нажми ещё раз." % (profile.total-profile.free)
        return
    parent_ui.garage.learn(-1)
    refresh()
    explain(0)
