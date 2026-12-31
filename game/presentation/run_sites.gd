extends Node3D

const CHEST := Color("ffce59")
const ARMORED := Color("65eaff")
const SIREN := Color("ff5486")
var sites: Array = []
var markers: Array[Node3D] = []
var captions: Array[Label3D] = []
var status := PackedInt32Array()
var active := ""
var models := {}

func reset() -> void:
    for marker in markers:
        marker.hide()
        marker.queue_free()
    markers.clear()
    captions.clear()
    sites.clear()
    active = ""
    status.clear()

func chest(arena, trim: String) -> ArrayMesh:
    var parts := [
        [Vector3(0,0.5,0),Vector3(2.2,0.92,1.42),"18293b"],
        [Vector3(0,1.25,0),Vector3(2.18,0.42,1.4),trim],
        [Vector3(0,1.5,0),Vector3(2,0.14,1.12),"584638"],
        [Vector3(0,0.14,0),Vector3(2.32,0.2,1.52),"45576a"]]
    for side in [-1,1]:
        parts.append([Vector3(side*0.8,0.9,0),Vector3(0.17,1.48,1.5),trim])
        parts.append([Vector3(0,1,side*0.74),Vector3(0.45,0.58,0.12),"0a111c"])
        parts.append([Vector3(0,1,side*0.83),Vector3(0.24,0.24,0.1),trim])
    return arena.model(parts)

func build(arena,yard,sim: GarageSim) -> void:
    if models.is_empty():
        models[25] = chest(arena,"ffb334")
        models[50] = chest(arena,"4edaff")
        models[0] = arena.model([
            [Vector3(0,0.2,0),Vector3(2,0.4,2),"3a4554"],
            [Vector3(0,1.05,0),Vector3(0.94,1.6,0.94),"a42d48"],
            [Vector3(0,1.15,0),Vector3(1,0.32,1),"ffbc42"],
            [Vector3(0,1.95,0),Vector3(1.6,0.32,1.6),"202534"],
            [Vector3(0,2.52,0),Vector3(1,0.86,1),"ff275b"],
            [Vector3(0,3,0),Vector3(0.76,0.15,0.76),"ffb5af"]])
    sites = sim.sites()
    for site in sites:
        var marker := Node3D.new()
        add_child(marker)
        markers.append(marker)
        var at: Vector2 = site.at
        marker.position = Vector3(at.x,yard.elevation(at.y,at.x),at.y)
        arena.place(marker,models[site.price])
        var ring = arena.fight.ring(tint(site),marker)
        ring.position.y = 0.13
        ring.scale = Vector3.ONE*2.15
        var caption := Label3D.new()
        caption.position.y = 3.8 if site.stars else 2.45
        caption.pixel_size = 0.017
        caption.font_size = 42
        caption.outline_size = 12
        caption.modulate = tint(site)
        caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        caption.visibility_range_end = 36
        marker.add_child(caption)
        captions.append(caption)
        marker.reset_physics_interpolation()

func tint(site: Dictionary) -> Color:
    if site.stars: return SIREN
    return ARMORED if site.reward==2 else CHEST

func refresh(frame: Dictionary) -> void:
    if status==frame.events: return
    status = frame.events
    active = ""
    for i in sites.size():
        var site: Dictionary = sites[i]
        markers[i].visible = status[i]>=0
        if status[i]>0:
            captions[i].text = "В БОЮ   %d" % status[i]
            active += "   "+"★".repeat(site.stars)+"  %d" % status[i]
        elif site.stars:
            captions[i].text = "СИРЕНА  "+"★".repeat(site.stars)
        else:
            captions[i].text = "%d мон." % site.price

func hint(frame: Dictionary, key: String) -> String:
    var site: Dictionary = sites[frame.nearby]
    var odds := "   •   Редкий или лучше %.0f%% за предмет" % frame.rare_chance
    if frame.rare_chance==100: odds = "   •   Минимум один редкий или лучше"
    if frame.legendary_only: odds = "   •   Минимум один легендарный"
    if not site.stars and frame.capacity_left<site.reward:
        return "Не хватает места для всей награды   •   Монеты останутся у тебя"
    if not frame.capacity_left: odds = "   •   Артефакты собраны"
    if site.blueprint: odds = "   +   Контрабандный чертёж"
    if site.stars:
        return key+"   Сирена "+"★".repeat(site.stars)+"   •   Врагов %d   •   Артефакты ×%d" % [site.enemies,mini(site.reward,frame.capacity_left)]+odds
    var title := "Ржавый ящик" if site.reward==1 else "Бронесундук"
    if frame.coins<site.price: return title+"   •   Не хватает %d мон." % (site.price-frame.coins)+odds
    return key+"   "+title+"   •   %d мон.   •   Артефакты ×%d" % [site.price,site.reward]+odds

func draw_map(radar: Control, factor: float) -> void:
    for i in sites.size():
        if status[i]<0: continue
        var site: Dictionary = sites[i]
        var p: Vector2 = site.at*factor
        if site.stars:
            radar.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-6),p+Vector2(6,5),p+Vector2(-6,5)]),SIREN)
            if status[i]>0: radar.draw_arc(p,8,0,TAU,20,Color.WHITE,1.5)
        else:
            radar.draw_rect(Rect2(p-Vector2.ONE*4,Vector2.ONE*8),tint(site))
            radar.draw_line(p-Vector2(4,0),p+Vector2(4,0),Color("32242d"),1.5)
