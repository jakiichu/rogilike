extends Node3D

const EXIT := Vector3(0,0,-17)
const STRIDE := 8
var raid: Workshop
const Yard = preload("res://presentation/foundry_yard.gd")
var yard: Yard

func surface(node: Node3D, point: Vector3, offset: float) -> void:
    node.position = point+Vector3.UP*offset
    node.rotation = Vector3.ZERO
    if yard:
        node.position.y += yard.elevation(point.z,point.x)
        node.rotation = yard.tilt(point)

var arms: Node3D
var swing: Tween
var slash_sprite: Sprite3D
var slash_texture: Texture2D
const SLASH_PATH := "res://art/vfx/slash_sheet.png"
const SLASH_FRAMES := 6
const SLASH_FRAME_TIME := 0.05
const KINDS := ["stick","hammer","ratchet","riveter"]
const GUNS := ["Палка","Кувалда","Трещотка","Заклёпочник"]
var held := {}
var stations := []
var melee := false
var sim: Skirmish
var upgraded := false
var finished := false
var state := {}
var robots := []
var warnings := []
var labels := []
var press: MeshInstance3D
var exit_marker: MeshInstance3D
var elite := StandardMaterial3D.new()
var gold := StandardMaterial3D.new()
var white := StandardMaterial3D.new()
var message := Label.new()
var banner := Label.new()
var levels := preload("res://presentation/level_panel.gd").new()
var hp_bar := ProgressBar.new()
var flash := ColorRect.new()
var effects := Node3D.new()

func mesh_node(mesh: Mesh, parent: Node3D) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.mesh = mesh
    parent.add_child(node)
    return node

func ring(color: Color, parent: Node3D) -> MeshInstance3D:
    var mesh := TorusMesh.new()
    mesh.inner_radius = 0.92
    mesh.outer_radius = 1.0
    mesh.rings = 40
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    mesh.material = material
    var node := mesh_node(mesh,parent)
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return node

func build(robot: Mesh) -> void:
    add_child(effects)
    gold.albedo_color = Color("ffae22")
    white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    elite.albedo_color = Color("fd4282")
    for i in 32:
        var body := mesh_node(robot,self)
        robots.append(body)
        warnings.append(ring(Color("ff3524"),self))
        var label := Label3D.new()
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.font_size = 34
        label.pixel_size = 0.009
        label.outline_size = 10
        label.position.y = 1.42
        body.add_child(label)
        labels.append(label)
    press = ring(Color("ff405a"),self)
    exit_marker = ring(Color("39ffab"),self)
    exit_marker.position = EXIT+Vector3.UP*0.08
    exit_marker.scale = Vector3(2,1,2)
    var sign := Label3D.new()
    sign.text = "ВЫХОД"
    sign.position.y = 2.5
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign.modulate = Color("39ffab")
    exit_marker.add_child(sign)
    flash.size = Vector2(1280,720)
    flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(flash)
    var panel := PanelContainer.new()
    panel.position = Vector2(18,614)
    var style := StyleBoxFlat.new()
    style.bg_color = Color("101825ee")
    style.set_content_margin_all(12)
    panel.add_theme_stylebox_override("panel",style)
    var stack := VBoxContainer.new()
    stack.add_child(message)
    stack.add_child(hp_bar)
    panel.add_child(stack)
    add_child(panel)
    hp_bar.custom_minimum_size = Vector2(480,12)
    hp_bar.show_percentage = false
    var fill := StyleBoxFlat.new()
    fill.bg_color = Color("48eac4")
    hp_bar.add_theme_stylebox_override("fill",fill)
    banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    banner.size.x = 1280
    banner.position.y = 140
    banner.add_theme_font_size_override("font_size",25)
    banner.add_theme_constant_override("outline_size",7)
    add_child(banner)
    add_child(levels)
    for point in sim.stations():
        var color := Color("ffbd51") if stations.size()<2 else Color("57f5d1")
        var station := Node3D.new()
        add_child(station)
        station.position = Vector3(point.x,0.07,point.z)
        ring(color,station).scale = Vector3(point.y,1,point.y)
        var box := BoxMesh.new()
        box.size = Vector3(1.6,0.85,0.85) if stations.size()<2 else Vector3.ONE*0.52
        var item := mesh_node(box,station)
        item.position.y = box.size.y/2
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        box.material = material
        var label := Label3D.new()
        label.modulate = color
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.position.y = 1.45
        label.font_size = 44
        station.add_child(label)
        stations.append(station)
        station.hide()

func reset(active: bool, mods: bool) -> void:
    if swing and swing.is_valid(): swing.kill()
    slash_sprite = null
    melee = raid != null and raid.preview(-1,-1).melee
    visible = active
    for child in get_children():
        if child is Control: child.visible = active
    for child in effects.get_children(): child.queue_free()
    finished = false
    upgraded = mods
    state = {}
    levels.reset()
    for station in stations: station.hide()
    if not active: return
    exit_marker.get_child(0).text = "ЛИФТ" if raid else "ВЫХОД"
    if not raid: sim.start(mods)
    flash.color = Color.TRANSPARENT
    banner.text = ""
    message.text = ""
    press.hide()
    exit_marker.position = (yard.destination if yard else EXIT)+Vector3.UP*0.08
    exit_marker.hide()
    for i in robots.size():
        robots[i].hide()
        warnings[i].hide()

func trace(start: Vector3, end: Vector3, radius: float) -> void:
    var beam := BoxMesh.new()
    beam.size = Vector3(0.06,0.06,start.distance_to(end))
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = Color("ffda66" if upgraded else "89ffff")
    beam.material = material
    var node := mesh_node(beam,effects)
    node.position = (start+end)/2
    if start.distance_squared_to(end)>0.001:
        node.look_at(to_global(end),Vector3.RIGHT if absf((end-start).normalized().y)>0.99 else Vector3.UP)
    node.reset_physics_interpolation()
    node.create_tween().tween_callback(node.queue_free).set_delay(0.07)
    splash(end,radius)

func splash(end: Vector3, radius: float) -> void:
    if radius>0:
        var pulse := ring(Color("ffab38"),effects)
        surface(pulse,Vector3(end.x,0,end.z),0.09)
        pulse.scale = Vector3.ONE*0.2
        pulse.reset_physics_interpolation()
        var tween := pulse.create_tween()
        tween.tween_property(pulse,"scale",Vector3(radius,1,radius),0.14)
        tween.tween_callback(pulse.queue_free)

# Six-frame crescent slash sprite: appears in a few frames and fades out.
func slash(point: Vector3, size: float) -> void:
    if slash_texture == null:
        if not FileAccess.file_exists(SLASH_PATH):
            return
        var img := Image.load_from_file(SLASH_PATH)
        if img == null:
            return
        slash_texture = ImageTexture.create_from_image(img)
    if slash_sprite != null and is_instance_valid(slash_sprite):
        slash_sprite.queue_free()
    if swing and swing.is_valid():
        swing.kill()
    var sprite := Sprite3D.new()
    sprite.texture = slash_texture
    sprite.hframes = SLASH_FRAMES
    sprite.vframes = 1
    sprite.frame = 0
    sprite.pixel_size = 0.011 * size
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.shaded = false
    sprite.double_sided = true
    sprite.no_depth_test = true
    sprite.transparent = true
    sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    effects.add_child(sprite)
    sprite.global_position = point
    sprite.reset_physics_interpolation()
    slash_sprite = sprite
    var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    swing = tween
    for f in range(1, SLASH_FRAMES):
        tween.tween_interval(SLASH_FRAME_TIME)
        tween.tween_callback(_slash_frame.bind(sprite, f))
    tween.tween_interval(SLASH_FRAME_TIME)
    tween.tween_callback(sprite.queue_free)

func _slash_frame(sprite: Sprite3D, frame: int) -> void:
    if is_instance_valid(sprite):
        sprite.frame = frame

func bearing(offset: Vector3, yaw: float) -> String:
    var local := offset.rotated(Vector3.UP,-yaw)
    var sector := roundi(atan2(local.x,-local.z)*4/PI)
    return ["↑","↗","→","↘","↓","↙","←","↖"][posmod(sector,8)]

func step(hero, radius: float, power: int, yaw := 0.0) -> void:
    if finished: return
    var source := raid.simulate(hero.position,hero.dashed_this_tick,radius,power) if raid else sim.simulate(hero.position,hero.dashed_this_tick,radius,power)
    present(hero,yaw,source)

func present(hero, yaw: float, frame: Dictionary, coop := false) -> void:
    var previous_hp: int = state.get("hp",100)
    state = frame
    if state.perks.has("slots"):
        var slots: PackedByteArray = state.perks.slots
        melee = slots[0]<2
        arms.get_child(0).mesh = held[KINDS[slots[0]]]
        for i in stations.size():
            var station: Node3D = stations[i]
            station.visible = i<2 or slots[7+i]!=0
            station.get_child(2).text = ["ЯЩИК","ВЕРСТАК"][i] if i<2 else levels.PARTS[slots[7+i]]
    var danger := ""
    var soonest := 100.0
    var data: PackedFloat32Array = state.robots
    for i in robots.size():
        var k := i*STRIDE
        var body: MeshInstance3D = robots[i]
        var fresh := not body.visible
        body.visible = k<data.size() and data[k+2]>0
        warnings[i].hide()
        if not body.visible: continue
        var heavy := data[k+3]>100
        var summoned := bool(int(state.get("elites",0)) & (1<<i))
        body.scale = Vector3.ONE*(2.0 if summoned and data[k+3]>=800 else (1.45 if heavy else 1.0))
        body.position = Vector3(data[k],yard.elevation(data[k+1],data[k]) if yard else 0,data[k+1])
        var dir: Vector3 = hero.position-body.position
        body.rotation.y = atan2(dir.x,dir.z)
        if fresh: body.reset_physics_interpolation()
        var interceptor := data[k+7]>0
        body.material_override = white if data[k+6]>0 else (elite if summoned else (gold if interceptor else null))
        if not heavy and dir.length_squared()<12.25 and soonest>20:
            danger = "Контакт  %s    •    Прыжок или рывок" % bearing(-dir,yaw)
            soonest = 20
        labels[i].text = ("★ " if summoned else "")+str(int(data[k+2]))
        labels[i].modulate = Color("ffcb62" if heavy else "ffffff")
        if data[k+4]>0:
            if data[k+4]<soonest and dir.slide(Vector3.UP).length()<data[k+5]+0.6:
                soonest = data[k+4]
                danger = "Атака  %s    •    Прыжок или рывок" % bearing(-dir,yaw)
            var warning: MeshInstance3D = warnings[i]
            warning.show()
            surface(warning,Vector3(data[k],0,data[k+1]),0.06)
            warning.scale = Vector3(data[k+5],1,data[k+5])
    var start: Vector3 = hero.position+Vector3.UP
    var direct_start: int = state.hits.size()-state.get("extra_hits",0)
    if melee and direct_start<state.hits.size(): splash(hero.position,6.0)
    for i in state.hits.size():
        if i>=direct_start: start = hero.position+Vector3.UP
        var hit: Vector3 = state.hits[i]
        if yard: hit.y += yard.elevation(hit.z,hit.x)
        if melee and i==0:
            # No attack animation: a slash sprite appears at the target instead.
            slash(Vector3(hit.x, hit.y + 1.0, hit.z), clampf(state.splash, 2.0, 4.5))
            splash(hit,state.splash)
        else:
            trace(start,hit,state.splash)
        start = hit
    press.visible = state.countdown>0
    surface(press,state.strike,0)
    press.scale = Vector3(3,1,3)
    flash.color = Color(1,0.08,0.03,0.34 if state.hp<previous_hp else maxf(0,flash.color.a-0.025))
    hero.dash_period = state.perks.cooldown
    if not state.has("timers"): levels.render(state)
    if state.perks.has("slots") and not levels.site and state.hp>0:
        var inventory: PackedByteArray = state.perks.slots
        var carrying := inventory.slice(6,9).count(0)<3
        var destination: Node3D = stations[1 if carrying else 0]
        if carrying or inventory[0]==0:
            var delta_pos: Vector3 = destination.position-hero.position
            levels.build.text += "\n%s  %s  %d м" % ["Верстак" if carrying else "Ящик",bearing(delta_pos,yaw),roundi(delta_pos.length())]
    hp_bar.max_value = state.perks.max_hp
    hp_bar.value = state.hp
    var gun := "Трещотка + пружина + порох" if upgraded else "Трещотка"
    if state.perks.has("slots"): gun = GUNS[state.perks.slots[0]]
    message.text = "ОЗ %d    /    %s    /    Группа %d из 3    /    Осталось %d" % [state.hp,gun,state.group,state.remaining]
    if raid:
        message.text = "ОЗ %d    /    Этаж %d из 3    /    Осталось %d    /    К лифту после зачистки" % [state.hp,raid.floor_index()+1,state.remaining]
    exit_marker.visible = state.complete
    banner.text = danger
    if not coop and state.hp<=0:
        finished = true
        banner.text = "Гоблин погиб   •   Уничтожено %d\nR / Back   Повторить" % state.kills
        if raid: banner.text = "Гоблин погиб  •  Оружие и карманы сохранены\nR / Back   В мастерскую"
    elif state.complete:
        exit_marker.show()
        var offset: Vector3 = (exit_marker.position-hero.position).slide(Vector3.UP)
        banner.text = "Выход   %s   •   %d м" % [bearing(offset,yaw),roundi(offset.length())]
        if raid: banner.text = "Лифт   %s   •   %d м" % [bearing(offset,yaw),roundi(offset.length())]
        if not coop and offset.length()<=2 and hero.is_on_floor():
            finished = true
            banner.text = "Цех зачищен   •   %.2f с до зачистки\nR / Back   Повторить" % (state.ticks/60.0)
    elif state.countdown>0 and (danger.is_empty() or state.countdown<soonest):
        banner.text = "Удар пресса через %.1f с   •   Выйди из круга" % (state.countdown/60.0)
    elif state.wait>0:
        banner.text = "Подкрепление через %.1f с" % (state.wait/60.0)
