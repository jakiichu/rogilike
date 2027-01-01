extends Node3D

@export var start_in_garage := false
var pause_menu := preload("res://presentation/pause_menu.gd").new()
var garage := preload("res://presentation/garage.gd").new()

const PRESETS = [[200,500,false],[1000,3000,false],[1000,3000,true],[5000,10000,true]]
const Coop = preload("res://presentation/coop.gd")
const GoblinVisual = preload("res://presentation/goblin_visual.gd")
var coop: Coop
var run := Workshop.new()
var battle := Battle.new()
var bots := MultiMesh.new()
var bolts := MultiMesh.new()
var arms := Node3D.new()
var held := {}
var hero := preload("res://infrastructure/runner.gd").new()
var trial := preload("res://presentation/trial.gd").new()
var base_floor := StaticBody3D.new()
var course := StaticBody3D.new()
var combat_border := Node3D.new()
var training := false
var playing := false
var workshop := preload("res://presentation/workshop.gd").new()
var decks := preload("res://presentation/decks.gd").new()
var raiding := false
var foundry := false
var report := ""
var build_stats := ""
var upgraded := false
var fight := preload("res://presentation/encounter.gd").new()
var cam := preload("res://presentation/chase_camera.gd").new()
var hud := Label.new()
var ui_theme := Theme.new()
var route_hud := Label.new()
var last_yaw := 0.0
var preset := 1
var kills := 0
var impact_radius := 0.0
var impact_damage := 0
var trigger_down := false
var controller := preload("res://infrastructure/steam_controller.gd").new()
var wave := MeshInstance3D.new()
var pulse: Tween
var rails := StaticBody3D.new()
var bench := OS.get_cmdline_user_args().has("bench")
var capture := OS.get_cmdline_user_args().has("capture")
var samples := []
var begin := 0
var last := 0
var orbit_step := 0
var ticks := 0
var upload_us := 0

# Bake coloured boxes into a single mesh per model.
func model(parts: Array) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for part in parts:
        var box := BoxMesh.new()
        box.size = part[1]
        var arrays := box.get_mesh_arrays()
        for i in arrays[Mesh.ARRAY_INDEX]:
            st.set_color(Color(part[2]))
            st.set_normal(arrays[Mesh.ARRAY_NORMAL][i])
            st.add_vertex(arrays[Mesh.ARRAY_VERTEX][i] + part[0])
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    st.set_material(mat)
    st.index()
    return st.commit()

func place(parent: Node3D, mesh: Mesh) -> void:
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    parent.add_child(instance)

func batch(mm: MultiMesh, mesh: Mesh) -> void:
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = mesh
    var node := MultiMeshInstance3D.new()
    node.multimesh = mm
    add_child(node)

func scenery() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("ffc487")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("c3d4ff")
    env.ambient_light_energy = 0.55
    env.fog_enabled = true
    env.fog_density = 0.009
    env.fog_light_color = Color("ec9b6a")
    cam.environment = env
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-54,-33,0)
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 36
    sun.light_energy = 1.6
    add_child(sun)
    var parts := [[Vector3(0,-0.25,0),Vector3(150,0.5,150),"354351"]]
    for i in range(-72,73,4):
        parts.append([Vector3(i,0,0),Vector3(0.035,0.01,150),"637584"])
        parts.append([Vector3(0,0,i),Vector3(150,0.01,0.035),"637584"])
    var border := []
    for side in [-1,1]:
        for i in range(-64,65,4):
            for axis in [Vector3.RIGHT,Vector3.BACK]:
                var along := Vector3(axis.z,0,axis.x)
                var base: Vector3 = axis*side*67 + along*i
                var h := 5 + (i*i+17*i+1024)%19
                parts.append([base+Vector3.UP*h/2,Vector3(4,h,4),"4d3940"])
                parts.append([base+Vector3.UP*(h-2),Vector3(4.1,0.5,4.1),"ff8237"])
                parts.append([axis*side*60+along*i,Vector3.ONE*0.02+along*2+axis*0.25,"ffc337"])
                if abs(i) <= 20:
                    border.append([axis*side*20+along*i,Vector3.ONE*0.02+along*2+axis*0.25,"ffc337"])
    add_child(combat_border)
    place(combat_border,model(border))
    place(base_floor,model(parts))

func block(parent: StaticBody3D, center: Vector3, size: Vector3) -> void:
    var collider := CollisionShape3D.new()
    collider.shape = BoxShape3D.new()
    collider.shape.size = size
    collider.position = center
    parent.add_child(collider)

func ramp(start: Vector3, end: Vector3, width: float) -> void:
    var delta := end-start
    var across := delta.cross(Vector3.UP).normalized()
    var normal := across.cross(delta).normalized()
    var basis := Basis(across,normal,-delta.normalized())
    var size := Vector3(width,0.3,delta.length())
    var center := (start+end)/2-normal*0.15
    block(course,center,size)
    course.get_child(-1).basis = basis
    var parts := [[Vector3.ZERO,size,"387e88"]]
    for side in [-1,1]:
        parts.append([Vector3(side*(width/2-0.1),0.15,0),Vector3(0.2,0.03,size.z),"ffc145"])
    for k in int(size.z/2):
        parts.append([Vector3(0,0.16,size.z/2-k*2-1),Vector3(width-1,0.02,0.1),"72c5ba"])
    place(course,model(parts))
    course.get_child(-1).transform = Transform3D(basis,center)

func build_course() -> void:
    add_child(base_floor)
    block(base_floor,Vector3(0,-0.5,0),Vector3(150,1,150))
    add_child(course)
    var parts := []
    # Stepped route ahead, wall-jump alley on the left, dash gaps on the right.
    for spec in [[0,-6,5,1.5,4],[0,-13,5,3.0,4],[0,-19,7,4.5,3],
            [-6,-7,1,6,12],[-11,-7,1,6,12],[-8.5,-16,6,5,4],
            [9,-3,5,1.7,5],[13,-14,5,2.6,5],[9,9,5,2,5],[-10,9,7,3,3],
            [0,-34,8,4,9],[-42,-21,8,3,10],[-24,-22,8,3,8],
            [-37,-22,2,3,5],[-20,11,1,10,9],[-25,11,1,10,9],[-22.5,4,6,8,5]]:
        var center := Vector3(spec[0],spec[3]*0.5,spec[1])
        var size := Vector3(spec[2],spec[3],spec[4])
        block(course,center,size)
        parts.append([center,size,"263747"])
        parts.append([center+Vector3.UP*(size.y/2-0.13),Vector3(size.x+0.04,0.26,size.z+0.04),"ff991d"])
        parts.append([center+Vector3.UP*size.y/2,Vector3(size.x-0.25,0.03,size.z-0.25),"427585"])
        for side in [-1,1]:
            parts.append([center+Vector3.RIGHT*side*(size.x/2-0.2),Vector3(0.18,size.y-0.4,size.z+0.05),"658697"])
    # Press with a 1.25 m clearance and solid side supports.
    for side in [-1,1]:
        var post := Vector3(22,2,-34+side*3.5)
        block(course,post,Vector3(3,4,1))
        parts.append([post,Vector3(3,4,1),"20313d"])
    var press := Vector3(22,2.625,-34)
    block(course,press,Vector3(3,2.75,6))
    parts.append([press,Vector3(3,2.75,6),"c54522"])
    for i in 12:
        parts.append([Vector3(20.48,1.56,-36.75+i*0.5),Vector3(0.05,0.55,0.48),"ffbe32" if i%2 else "1b2432"])
    place(course,model(parts))
    ramp(Vector3(4,4,-34),Vector3(15,0,-34),7)
    ramp(Vector3(-42,0,-6),Vector3(-42,3,-16),7)
    for spec in [[Vector3(-8.5,6.8,-7),"ОТСКОКИ"], [Vector3(-22.5,10.8,11),"БАШНЯ"], [Vector3(22,4.55,-34),"ПОДКАТ"]]:
        var sign := Label3D.new()
        sign.position = spec[0]
        sign.text = spec[1]
        sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        sign.font_size = 72
        sign.pixel_size = 0.008
        sign.outline_size = 14
        course.add_child(sign)
    # Edge walls leave the middle of the combat arena unobstructed.
    add_child(rails)
    var edges := []
    for side in [-1,1]:
        var center := Vector3(side*20.5,2.5,0)
        block(rails,center,Vector3(1,5,32))
        edges.append([center,Vector3(1,5,32),"273c50"])
        for y in [1.0,2.5,4.0]:
            edges.append([Vector3(side*19.98,y,0),Vector3(0.04,0.12,32),"43ffd4"])
    place(rails,model(edges))
    course.add_child(trial)
    trial.build(self)

func show_impact(radius: float, damage: int) -> void:
    impact_radius = radius
    impact_damage = damage
    if pulse: pulse.kill()
    wave.position = hero.position + Vector3.UP*0.1
    wave.scale = Vector3.ONE*0.15
    wave.visible = true
    wave.reset_physics_interpolation()
    pulse = create_tween()
    pulse.tween_property(wave,"scale",Vector3(radius,1,radius),0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    pulse.tween_callback(wave.hide)

func _ready() -> void:
    # Resolve HUD symbols once instead of looking up system fonts for each text change.
    var symbols := SystemFont.new()
    symbols.font_names = PackedStringArray(["DejaVu Sans","Segoe UI Symbol","Apple Symbols"])
    var font := FontVariation.new()
    font.base_font = ThemeDB.fallback_font
    font.fallbacks = [symbols]
    ui_theme.default_font = font
    for control in [hud,route_hud,fight.levels,fight.banner]:
        control.theme = ui_theme
    run.initialize(randi())
    workshop.run = run
    fight.sim = Skirmish.new()
    trial.records = preload("res://infrastructure/trial_records.gd").new()
    add_child(hero)
    var ring := TorusMesh.new()
    ring.outer_radius = 1.0
    ring.inner_radius = 0.91
    ring.rings = 64
    var glow := StandardMaterial3D.new()
    glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    glow.albedo_color = Color("ffcd49")
    ring.material = glow
    wave.mesh = ring
    wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    wave.hide()
    add_child(wave)
    hero.impact.connect(show_impact)
    if not (bench or capture):
        get_tree().physics_interpolation = true
    add_child(cam)
    scenery()
    build_course()
    training = not (bench or capture)
    var goblin := GoblinVisual.new()
    goblin.body = hero
    hero.visual.add_child(goblin)
    # Weapons live in the right hand bone attached to the animated skeleton.
    goblin.hold(arms)
    # Local +Y runs along the handle. The melee modifier aligns it to the grip.
    held.stick = model([
        [Vector3(0,-0.10,0),Vector3(0.11,0.18,0.11),"55312a"],
        [Vector3(0,0.45,0),Vector3(0.061,0.9,0.061),"a65e2f"],
        [Vector3(0,1.15,0),Vector3(0.17,0.6,0.17),"cd8540"],
        [Vector3(0,1.48,0),Vector3(0.19,0.08,0.19),"ffcd81"]])
    held.hammer = model([
        [Vector3(0,-0.10,0),Vector3(0.11,0.18,0.11),"55312a"],
        [Vector3(0,0.30,0),Vector3(0.06,0.60,0.06),"663824"],
        [Vector3(0,1.10,0),Vector3(0.09,1.0,0.09),"a65e2f"],
        [Vector3(0,1.72,0),Vector3(1.15,0.62,0.55),"405264"],
        [Vector3(0,1.72,0),Vector3(0.46,0.7,0.62),"ffa224"],
        [Vector3(0.62,1.72,0),Vector3(0.16,0.74,0.66),"a3b6ba"],
        [Vector3(-0.62,1.72,0),Vector3(0.16,0.74,0.66),"a3b6ba"]])
    held.ratchet = model([
        [Vector3(0,0.0,0),Vector3(0.13,0.26,0.15),"55312a"],
        [Vector3(0,0.47,0),Vector3(0.16,0.82,0.22),"e9af31"],
        [Vector3(0,1.0,0),Vector3(0.10,0.34,0.12),"6f6a2c"],
        [Vector3(0,0.45,-0.17),Vector3(0.12,0.5,0.12),"3a3d42"]])
    held.riveter = model([
        [Vector3(0,0.0,0),Vector3(0.14,0.28,0.16),"55312a"],
        [Vector3(0,0.55,0),Vector3(0.20,0.95,0.30),"48889a"],
        [Vector3(0,1.12,0),Vector3(0.34,0.28,0.34),"ff7731"]])
    held.stick.resource_name = "stick"
    held.hammer.resource_name = "hammer"
    place(arms,held.stick)
    fight.levels.controller = controller
    fight.held = held
    fight.arms = arms
    batch(bots,model([
        [Vector3(0,0.27,0),Vector3(0.54,0.5,0.48),"192435"],
        [Vector3(0,0.74,0),Vector3(0.84,0.62,0.64),"b43526"],
        [Vector3(0,0.8,0.32),Vector3(0.74,0.27,0.09),"211d2b"],
        [Vector3(0,0.8,0.38),Vector3(0.46,0.1,0.04),"ffcb32"]]))
    add_child(fight)
    var drone_parts := [
        [Vector3(0,0.65,0),Vector3(0.82,0.54,0.85),"25374e"],
        [Vector3(0,0.72,0.44),Vector3(0.56,0.16,0.08),"5efaff"],
        [Vector3(0,0.36,0),Vector3(0.45,0.26,0.45),"ff5632"],
        [Vector3(0,0.78,0),Vector3(1.95,0.14,0.28),"5885ad"]]
    for side in [-1,1]:
        drone_parts.append([Vector3(side*0.83,0.72,0),Vector3(0.42,0.48,0.68),"233143"])
        drone_parts.append([Vector3(side*0.83,0.44,0),Vector3(0.32,0.12,0.48),"60faff"])
        drone_parts.append([Vector3(side*0.83,1.0,0),Vector3(0.49,0.12,0.77),"42d9eb"])
    var bomber := model(drone_parts)
    for part in drone_parts:
        if part[2] in ["5efaff","60faff","42d9eb"]: part[2] = "ff773c"
    for side in [-1,1]:
        drone_parts.append([Vector3(side*0.52,0.5,0.46),Vector3(0.23,0.24,1.1),"242130"])
        drone_parts.append([Vector3(side*0.52,0.5,1.04),Vector3(0.26,0.26,0.15),"ffb339"])
    fight.build(bots.mesh,bomber,model(drone_parts))
    fight.visible = false
    var tracer := BoxMesh.new()
    tracer.size = Vector3(0.042,0.042,0.27)
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = Color("74ffec")
    tracer.material = mat
    batch(bolts,tracer)
    var panel := PanelContainer.new()
    panel.position = Vector2(18,18)
    var style := StyleBoxFlat.new()
    style.bg_color = Color("101825e8")
    style.set_content_margin_all(12)
    panel.add_theme_stylebox_override("panel",style)
    var route_panel := PanelContainer.new()
    route_panel.position = Vector2(18,620)
    route_panel.add_theme_stylebox_override("panel",style)
    route_panel.add_child(route_hud)
    route_hud.add_theme_color_override("font_color",Color("69ffe0"))
    add_child(route_panel)
    panel.add_child(hud)
    add_child(panel)
    hud.add_theme_color_override("font_color",Color("afffe3"))
    add_child(decks)
    decks.build(self)
    for node in [hero,rails,fight,wave,combat_border]:
        node.reparent(decks)
    add_child(workshop)
    workshop.depart.connect(start_route)
    workshop.continued.connect(continue_route)
    workshop.closed.connect(reset)
    controller.refresh()
    controller.select(Input.get_connected_joypads())
    var args := OS.get_cmdline_user_args()
    args.erase("steam-controller")
    args.erase("steam-input")
    args.erase("standard-input")
    add_child(garage)
    garage.build(self)
    add_child(pause_menu)
    pause_menu.lobby_requested.connect(return_to_lobby)
    if not args.is_empty() and args[0] in ["host","join"]:
        coop = Coop.new()
        coop.name = "Coop"
        add_child(coop)
        coop.setup(self,args)
        return
    if args.has("craft"):
        open_workshop()
        return
    if start_in_garage and not (bench or capture or args.has("training")):
        garage.enter(garage.requested_seed<0,garage.requested_seed,garage.requested_yard)
        return
    if bench:
        DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
        preset = 0
    reset()

func open_workshop(summary := "Выбери оружие, поставь примочки и модификацию корпуса.") -> void:
    raiding = false
    playing = false
    training = true
    run.retreat()
    reset()
    workshop.open(summary)

func start_route(hard: bool) -> void:
    raiding = true
    playing = true
    training = false
    foundry = hard
    report = ""
    var current := run.preview(-1,-1)
    upgraded = current.blast>0
    build_stats = workshop.gun_name()+"   /   "+workshop.stats(current)
    reset()

func ride_lift() -> void:
    if run.extract():
        workshop.pack()

func continue_route() -> void:
    if run.finished():
        open_workshop("Выезд завершён. Оружие и три кармана вернулись в мастерскую.")
    else:
        start_route(foundry)

func reset() -> void:
    if controller.enabled and DisplayServer.get_name()!="headless":
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    decks.set_floor(run.floor_index() if raiding else -1)
    fight.raid = run if raiding else null
    kills = 0
    if playing != fight.visible:
        cam.distance = 10.0 if playing else 6.7
    var kind: String = run.preview(-1,-1).kind if raiding else ("stick" if training else "ratchet")
    arms.get_child(0).mesh = held[kind]
    fight.reset(playing,upgraded)
    route_hud.get_parent().visible = training
    wave.hide()
    impact_radius = 0
    rails.visible = not (training or bench or capture)
    rails.collision_layer = 1 if rails.visible else 0
    combat_border.visible = not training
    course.visible = training
    course.collision_layer = 1 if training else 0
    hero.arena_limit = 60 if training else 20
    hero.wall_run_enabled = raiding and run.can_wall_run()
    hero.restart()
    hero.visible = true
    trial.reset()
    last_yaw = 0
    cam.yaw = 0
    cam.pitch = 0.68 if playing else 0.41
    cam.height = decks.position.y+1.55
    cam.arm = cam.distance
    if not (bench or capture):
        cam.follow(hero,0)
        cam.reset_physics_interpolation()
    var cfg: Array = [0,0,false] if training or playing else PRESETS[preset]
    battle.setup(cfg[0],cfg[1],cfg[2])
    bots.instance_count = cfg[0]
    bolts.instance_count = cfg[1]
    samples.clear()
    orbit_step = 0
    begin = Time.get_ticks_usec()
    ticks = 0
    upload_us = 0

func retry_gate() -> void:
    if not training or trial.next == 0 or trial.next >= trial.PATH.size(): return
    hero.restart()
    hero.position = trial.PATH[trial.next-1] + Vector3.UP*0.05
    var dir: Vector3 = trial.PATH[trial.next]-hero.position
    cam.yaw = atan2(-dir.x,-dir.z)
    last_yaw = cam.yaw
    hero.facing = Vector3.FORWARD.rotated(Vector3.UP,cam.yaw)
    hero.rotation.y = cam.yaw
    hero.reset_physics_interpolation()
    cam.height = hero.position.y+1.55
    cam.follow(hero,0)
    cam.reset_physics_interpolation()

func return_to_lobby() -> void:
    if coop:
        if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
        multiplayer.multiplayer_peer = null
        coop.mate.queue_free()
        coop.queue_free()
        coop = null
    if raiding:
        run.retreat()
        raiding = false
    garage.enter(true)

func _input(event: InputEvent) -> void:
    if pause_menu.visible: return
    if garage.inventory.visible:
        if garage.inventory.command(event): get_viewport().set_input_as_handled()
        return
    if not (bench or capture or workshop.visible) and event is InputEventKey and event.pressed and not event.echo and KEY_ESCAPE in [event.keycode,event.physical_keycode]:
        get_viewport().set_input_as_handled()
        garage.buttons = 0
        hero.wants_dash = false
        hero.wants_slam = false
        hero.jump_buffer = 0
        pause_menu.open(garage.active and garage.home,coop!=null)
        return
    controller.observe(event)
    if not coop and not workshop.visible and not raiding and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_8 and not (bench or capture):
        garage.enter(true)
        get_viewport().set_input_as_handled()
        return
    if garage.active:
        if garage.command(event): get_viewport().set_input_as_handled()
        return
    if not playing or fight.finished or workshop.visible: return
    var choice := fight.levels.command(event,fight.state)
    if choice<0: return
    get_viewport().set_input_as_handled()
    if fight.levels.site:
        var order: Array = fight.levels.order(choice,fight.state.perks)
        if order.is_empty(): return
        if coop and not coop.lan.hosting:
            coop.lan.craft.rpc_id(1,coop.lan.epoch,order[0],order[1],order[2],order[3])
        else:
            fight.sim.craft(0,order[0],order[1],order[2],order[3])
        return
    var serial: int = fight.state.perks.spent
    if coop and not coop.lan.hosting:
        coop.lan.upgrade.rpc_id(1,coop.lan.epoch,serial,choice)
    elif raiding:
        run.choose(serial,choice)
    else:
        fight.sim.choose(0,serial,choice)

func _unhandled_input(event: InputEvent) -> void:
    if pause_menu.visible or workshop.visible or garage.inventory.visible: return
    if garage.active:
        if event is InputEventKey and event.pressed and event.physical_keycode in [KEY_0,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7]:
            garage.leave()
        elif event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_START:
            garage.leave()
    var mapped := controller.desktop_button(event)
    if mapped>=0:
        var button := InputEventJoypadButton.new()
        button.button_index = mapped
        button.pressed = true
        event = button
    if coop:
        if event is InputEventKey and event.pressed:
            if event.physical_keycode==KEY_R:
                if fight.finished: coop.lan.restart()
                return
            if event.physical_keycode>=KEY_0 and event.physical_keycode<=KEY_7: return
        if event is InputEventJoypadButton and event.pressed:
            if event.button_index==JOY_BUTTON_BACK:
                if fight.finished: coop.lan.restart()
                return
            if event.button_index in [JOY_BUTTON_Y,JOY_BUTTON_START]: return
    if not (bench or capture):
        var menu: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_7
        var pad_menu: bool = event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_START
        if menu or pad_menu:
            if not raiding or fight.finished: open_workshop()
            return
        if raiding:
            if event is InputEventKey and event.pressed:
                if event.physical_keycode==KEY_R:
                    open_workshop("Выезд прерван. Оружие и карманы сохранены.")
                    return
                if event.physical_keycode in [KEY_0,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6]: return
            if event is InputEventJoypadButton and event.pressed:
                if event.button_index==JOY_BUTTON_Y: return
                if event.button_index==JOY_BUTTON_BACK:
                    open_workshop("Выезд прерван. Оружие и карманы сохранены.")
                    return
    if bench or capture: return
    if event is InputEventMouseButton and event.pressed:
        match event.button_index:
            MOUSE_BUTTON_LEFT:
                if controller.desktop and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
                    hero.wants_slam = true
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            MOUSE_BUTTON_WHEEL_UP: cam.distance = maxf(3.0,cam.distance-0.6)
            MOUSE_BUTTON_WHEEL_DOWN: cam.distance = minf(12.0,cam.distance+0.6)
    if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
        cam.orbit(event.screen_relative*0.003)
    if event is InputEventJoypadButton and event.pressed:
        if controller.jump_button(event.button_index):
            hero.jump()
            return
        if controller.dash_button(event.button_index):
            hero.wants_dash = true
            return
        match event.button_index:
            JOY_BUTTON_B:
                if controller.enabled: retry_gate()
            JOY_BUTTON_Y:
                if playing and upgraded:
                    playing = false
                    training = true
                else:
                    upgraded = playing
                    playing = true
                    training = false
                reset()
            JOY_BUTTON_X: retry_gate()
            JOY_BUTTON_BACK: reset()
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode >= KEY_1 and event.keycode <= KEY_4:
            training = false
            playing = false
            preset = event.keycode-KEY_1
            reset()
        match event.physical_keycode:
            KEY_0: playing = false; training = true; reset()
            KEY_5, KEY_6:
                playing = true
                training = false
                upgraded = event.physical_keycode == KEY_6
                reset()
            KEY_F: retry_gate()
            KEY_R: reset()
            KEY_SPACE: hero.jump()
            KEY_C: hero.wants_slam = true
            KEY_SHIFT: hero.wants_dash = true

func _physics_process(dt: float) -> void:
    if workshop.visible or garage.inventory.visible: return
    if playing and fight.finished: return
    if pause_menu.visible:
        if coop:
            coop.tick(dt,Vector3.ZERO,false,false,0,0)
            cam.follow(hero,dt)
        return
    var was_enabled := controller.enabled
    controller.refresh()
    if controller.enabled and not was_enabled and DisplayServer.get_name()!="headless":
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if bench or capture:
        var a := orbit_step*0.012
        orbit_step += 1
        hero.position = Vector3(cos(a),0,sin(a))*8
        hero.rotation.y = -a + PI
        var pivot := hero.position+Vector3.UP
        cam.position = pivot + Vector3(0,sin(0.62),cos(0.62))*10
        cam.look_at(pivot-Vector3(0,0,3))
    else:
        var stick := Vector3.ZERO
        stick.x = int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A))
        stick.z = int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W))
        var ctrl := Input.is_physical_key_pressed(KEY_CTRL)
        var slide := ctrl and not controller.desktop
        var hop := Input.is_physical_key_pressed(KEY_SPACE)
        if controller.desktop:
            if stick.is_zero_approx(): stick = controller.digital_move()
            hop = ctrl if garage.active else hop or ctrl
            slide = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
            hop = hop or Input.is_mouse_button_pressed(MOUSE_BUTTON_XBUTTON1)
        var trigger := false
        controller.select(Input.get_connected_joypads())
        var pad := controller.device
        if pad>=0:
            trigger = Input.get_joy_axis(pad,JOY_AXIS_TRIGGER_RIGHT)>0.5
            slide = slide or Input.get_joy_axis(pad,JOY_AXIS_TRIGGER_LEFT)>0.4
            hop = hop or controller.jump_held()
            var move := Vector3(Input.get_joy_axis(pad,JOY_AXIS_LEFT_X),0,Input.get_joy_axis(pad,JOY_AXIS_LEFT_Y))
            if move.length()>0.2: stick = move
            var look := Vector2(Input.get_joy_axis(pad,JOY_AXIS_RIGHT_X),Input.get_joy_axis(pad,JOY_AXIS_RIGHT_Y))
            if look.length()>0.2:
                cam.orbit(look*Vector2(3,2)*dt)
        if not garage.active and trigger and not trigger_down: hero.wants_slam = true
        trigger_down = trigger
        stick = stick.limit_length()
        impact_radius = 0
        var move_dir := stick.rotated(Vector3.UP,cam.yaw)
        if garage.active and hero.wants_dash:
            garage.buttons |= 1
            hero.wants_dash = false
        if coop: coop.tick(dt,move_dir,slide,hop,stick.x,cam.yaw-last_yaw)
        else: hero.simulate(dt,move_dir,slide,hop,stick.x,cam.yaw-last_yaw)
        last_yaw = cam.yaw
        cam.follow(hero,dt)
        hero.visible = cam.arm > 0.85
        if coop: return
        if garage.active:
            garage.tick()
            return
        if playing:
            fight.step(hero,impact_radius,impact_damage,cam.yaw)
            kills = fight.state.kills
            if raiding and fight.finished and fight.state.hp>0: ride_lift()
            return
        if training:
            trial.advance(hero.position,dt)
            return
    var start := Time.get_ticks_usec()
    kills = battle.tick(hero.position.x,hero.position.z,impact_radius,impact_damage)
    bots.buffer = battle.robots()
    bolts.buffer = battle.bolts()
    upload_us += Time.get_ticks_usec()-start
    ticks += 1

func _process(_dt: float) -> void:
    if garage.active or workshop.visible: return
    if coop:
        hud.text = "КООП   /   "+coop.lan.status
        if coop.lan.active:
            hud.text += "   •   %d / 32   •   Напарник %d ОЗ" % [kills,coop.other_hp]
            if not coop.lan.hosting and not fight.finished:
                hud.text += "\n"+coop.lan.stats.summary()
        else:
            fight.banner.text = coop.lan.status
        return
    var now := Time.get_ticks_usec()
    var elapsed := now-begin
    if bench or capture:
        hud.text = "GOBLIN OVERDRIVE    /    %d FPS\n%d robots    %d shots    %d kills\n[1–4] Load    [RMB] Orbit    [Shift] Dash" % [Engine.get_frames_per_second(),bots.instance_count,bolts.instance_count,kills]
    else:
        var speed := hero.velocity.slide(Vector3.UP).length()
        var mode := "ПОЛИГОН" if training else "БОЙ  •  %d роботов  •  %d убито" % [bots.instance_count,kills]
        if playing: mode = "ЦЕХ   •   %d / 32" % kills
        var state := "ГОТОВ" if hero.dash_ready() else "ЗАРЯДКА"
        hud.text = "%s    /    %d FPS    /    %.1f м/с    /    РЫВОК  %s\n7   Мастерская     5–6   Бой     0   Полигон     R   Заново" % [mode,Engine.get_frames_per_second(),speed,state]
        hud.text += "\nCtrl   Подкат     Space   Банихоп     " + ("ПОДКАТ" if hero.sliding else "Серия ×%d" % hero.hops)
        if raiding:
            var site := "ЛИТЕЙНАЯ  ★★★★★" if foundry else "СВАЛКА  ★★"
            hud.text = "%s    /    Этаж %d    /    %d FPS\n%s\n%s" % [site,run.floor_index()+1,Engine.get_frames_per_second(),build_stats,report]
        if hero.running_wall: hud.text += "    БЕГ ПО СТЕНЕ"
        if hero.slamming: hud.text += "    СЛЭМ"
        elif wave.visible: hud.text += "    УДАР  %d" % impact_damage
        elif not hero.is_on_floor(): hud.text += "    C / RT   Слэм"
        if hero.strafing: hud.text += "    AIR STRAFE"
        if training: route_hud.text = trial.status(hero.position,cam.yaw) + "\nF   К точке     A/D + поворот камеры   Air Strafe"
    if capture and elapsed>2500000:
        get_viewport().get_texture().get_image().save_png("/tmp/goblin-screen.png")
        get_tree().quit()
    if bench and elapsed>=1500000:
        if samples.is_empty():
            ticks = 0
            upload_us = 0
        samples.append((now-last)/1000.0)
        if elapsed>=6500000 and ticks>0:
            samples.sort()
            var n := samples.size()
            print("BENCH ",PRESETS[preset]," viewport=",get_viewport().size," frames=",n," ticks=",ticks," p50=",samples[n/2]," p95=",samples[int(n*0.95)]," p99=",samples[int(n*0.99)]," tick+upload_ms=",upload_us/float(ticks)/1000)
            preset += 1
            if preset == PRESETS.size(): get_tree().quit()
            else: reset()
    last = now
