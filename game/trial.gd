extends Node3D

# Gate centres at foot level, in race order. The first is the starting line.
const PATH := [
    Vector3(0,0,-2), Vector3(0,4.5,-19), Vector3(0,4,-34),
    Vector3(16,0,-34), Vector3(28,0,-34), Vector3(42,0,-21),
    Vector3(42,0,43), Vector3(-32,0,43), Vector3(-42,0,32),
    Vector3(-42,0,-5), Vector3(-24,3,-22)
]
const HINTS := [
    "Старт • пройди под аркой", "Поднимись по платформам", "Прыгни и сделай рывок через разрыв",
    "Направо по скату", "Подкат под прессом", "Поворот вправо • D + камера вправо",
    "Прямая • держи прыжок", "Поверни вправо и продолжай серию", "Правый вираж",
    "Разгон к трамплину", "Вверх по рампе и направо", "Финиш"
]
const SAVE := "user://yard_v1.cfg"
var gates: Array[Node3D] = []
var next := 0
var elapsed := 0.0
var best := 0.0
var record := false
var file := SAVE

func build(arena) -> void:
    var config := ConfigFile.new()
    if config.load(file) == OK:
        best = config.get_value("trial","best",0.0)
    var marks := []
    for i in PATH.size():
        var gate := Node3D.new()
        add_child(gate)
        gates.append(gate)
        gate.position = PATH[i]
        var dir: Vector3 = PATH[i]-PATH[maxi(i-1,0)] if i else Vector3.FORWARD
        gate.rotation.y = atan2(-dir.x,-dir.z)
        var frame := []
        for side in [-1,1]:
            frame.append([Vector3(side*3,2,0),Vector3(0.18,4,0.25),"ffffff"])
        frame.append([Vector3(0,4,0),Vector3(6.15,0.24,0.25),"ffffff"])
        arena.place(gate,arena.model(frame))
        var label := Label3D.new()
        label.text = "СТАРТ" if i==0 else ("ФИНИШ" if i==PATH.size()-1 else "%02d" % i)
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.position.y = 4.65
        label.font_size = 84
        label.pixel_size = 0.009
        label.outline_size = 16
        gate.add_child(label)
        if i > 0 and PATH[i].y == 0 and PATH[i-1].y == 0:
            var count := int(dir.length()/3)
            for k in count:
                var point: Vector3 = PATH[i-1].lerp(PATH[i],float(k)/count)
                for side in [-1,1]:
                    var edge: Vector3 = point + dir.normalized().cross(Vector3.UP)*side*3
                    marks.append([edge+Vector3.UP*0.02,Vector3(0.34,0.03,0.34),"ffc23b"])
    arena.place(self,arena.model(marks))
    reset()

func reset() -> void:
    next = 0
    elapsed = 0
    record = false
    highlight()

func highlight() -> void:
    for i in gates.size():
        gates[i].visible = i >= next or i == gates.size()-1
        var mat := StandardMaterial3D.new()
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.albedo_color = Color("42ffe2" if i==next else ("415260" if i<next else "ffb236"))
        gates[i].get_child(0).material_override = mat
        gates[i].get_child(1).modulate = mat.albedo_color

func advance(pos: Vector3, dt: float) -> void:
    if next >= gates.size(): return
    if next > 0: elapsed += dt
    var local := gates[next].to_local(pos)
    if absf(local.z)>0.55 or absf(local.x)>3 or local.y < -0.15 or local.y>3.9:
        return
    next += 1
    highlight()
    if next == gates.size() and (best == 0 or elapsed < best):
        best = elapsed
        record = true
        var config := ConfigFile.new()
        config.set_value("trial","best",best)
        if config.save(file) != OK: push_warning("Не удалось сохранить рекорд")

func status(pos: Vector3, yaw: float) -> String:
    var result := "%.2f с   /   Рекорд %s" % [elapsed,("%.2f с" % best) if best>0 else "—"]
    if next == gates.size():
        return result + ("   НОВЫЙ РЕКОРД" if record else "   ФИНИШ") + "   •   R заново"
    var offset: Vector3 = (PATH[next]-pos).rotated(Vector3.UP,-yaw)
    var angle := atan2(offset.x,-offset.z)
    var arrow: String = ["↑","↗","→","↘","↓","↙","←","↖"][posmod(roundi(angle*4/PI),8)]
    return result + "   %s  %d м   /   %02d   %s" % [arrow,roundi(offset.length()),next,HINTS[next]]
