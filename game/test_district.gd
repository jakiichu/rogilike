extends SceneTree
var failed := false
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://garage.tscn").instantiate()
    var g = scene.garage
    g.store.file = "user://test_district_%d.cfg" % OS.get_process_id()
    root.add_child(scene)
    await physics_frame
    scene.set_physics_process(false)
    var hero = scene.hero
    if g.requested_seed>=0:
        check(g.map_seed==g.requested_seed and not g.home,"command line seed")
        g.enter(true)
    g.open_inventory()
    g.inventory.map_button.grab_focus()
    var pad := InputEventJoypadButton.new()
    pad.pressed = true
    pad.button_index = JOY_BUTTON_A
    root.push_input(pad)
    check(g.yard!=g.fixed_yard and not g.inventory.visible,"controller starts generated map")
    for i in 10:
        g.enter(false,1234+i)
        await physics_frame
        var yard = g.yard
        check(not scene.base_floor.collision_layer and yard.layout.centers.size()>=17 and g.frame.remaining==4,"generated %d" % i)
        for j in range(0,yard.layout.links.size(),2):
            var a: Vector3 = yard.layout.centers[yard.layout.links[j]]
            var b: Vector3 = yard.layout.centers[yard.layout.links[j+1]]
            var p := (a+b)/2
            var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*2,1)
            var hit = scene.get_world_3d().direct_space_state.intersect_ray(ray)
            if hit.is_empty() or absf(hit.position.y-yard.elevation(p.z,p.x))>0.1:
                check(false,"bridge collision %d" % j)
        if i==0 and DisplayServer.get_name()!="headless":
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/tmp/district.png")
            scene.cam.position = Vector3(10,128,62)
            scene.cam.look_at(Vector3.ZERO)
            scene.cam.reset_physics_interpolation()
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/tmp/district-overview.png")
    var points = g.sim.sites()
    check(points.size()==11,"district sites")
    var plan = g.yard.layout
    var e := InputEventKey.new()
    e.physical_keycode = KEY_F10
    e.pressed = true
    root.push_input(e)
    check(g.sim.sites()==points,"seed repeats site layout")
    check(g.yard.layout==plan and g.frame.kills==0,"repeat seed")
    for j in 160:
        await physics_frame
        hero.simulate(1.0/60,Vector3.FORWARD)
    check(hero.position.z < -21 and hero.is_on_floor() and absf(hero.position.y-4)<0.1,"walk uphill")
    g.tick()
    hero.position.y=-15
    g.tick()
    check(hero.position.z < -20 and hero.position.y>=4,"fall recovery")
    e.physical_keycode = KEY_F9
    root.push_input(e)
    check(g.yard.layout!=plan,"reroll")
    g.enter(true)
    check(scene.base_floor.collision_layer==1 and scene.base_floor.visible and g.home,"restore floor")
    g.enter(false)
    check(g.yard==g.fixed_yard and g.yard.visible,"original yard")
    quit(1 if failed else 0)
