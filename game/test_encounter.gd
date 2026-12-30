extends SceneTree

var failed := false

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    var fight = scene.fight
    var key := InputEventKey.new()
    key.pressed = true
    key.physical_keycode = KEY_5
    scene._unhandled_input(key)
    await physics_frame
    await physics_frame
    check(fight.melee and fight.state.perks.slots[0]==0,"empty start with stick")
    scene.hero.position = Vector3(0,0,-4)
    for i in 2: await physics_frame
    key.physical_keycode = KEY_E
    root.push_input(key)
    for i in 95: await physics_frame
    check(fight.state.group==1 and scene.kills>0,"auto fire")
    if DisplayServer.get_name() != "headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-fight.png")
    for spot in [Vector3(-6,0,-3),Vector3(6,0,-3),Vector3(0,0,5)]:
        scene.hero.position = spot
        for i in 2: await physics_frame
    for code in [KEY_Q,KEY_E]:
        key.physical_keycode = code
        root.push_input(key)
        for i in 2: await physics_frame
    check(fight.state.perks.slots.slice(0,4)==PackedByteArray([2,2,1,2]) and fight.state.splash>0,"craft during combat")
    for i in 900:
        await physics_frame
        if fight.finished: break
    check(fight.finished and fight.state.hp==0,"death")
    key.physical_keycode = KEY_R
    scene._unhandled_input(key)
    await physics_frame
    check(not fight.finished and fight.state.hp==100 and scene.kills==0,"restart")
    key.physical_keycode = KEY_6
    scene._unhandled_input(key)
    scene.set_physics_process(false)
    var hero = scene.hero
    var ricochet := false
    for i in 1800:
        await physics_frame
        var a := i*0.017
        hero.position = Vector3(cos(a),0,sin(a))*9
        hero.dashed_this_tick = fight.state.get("countdown",0)==1
        fight.step(hero,0,0)
        if fight.state.hits.size()>1: ricochet = true
        if fight.state.complete or fight.finished: break
    check(ricochet and fight.state.complete and fight.state.kills==32,"upgrade and clear")
    hero.position = fight.EXIT
    hero.move_and_slide()
    fight.step(hero,0,0)
    check(fight.finished and fight.state.hp>0,"exit")
    key.physical_keycode = KEY_0
    scene._unhandled_input(key)
    check(scene.training and not fight.visible and not fight.banner.visible,"return to training")
    quit(1 if failed else 0)
