extends SceneTree

var failed := false
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func press(code: int) -> void:
    for down in [true,false]:
        var event := InputEventKey.new()
        event.physical_keycode = code
        event.pressed = down
        root.push_input(event)

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://garage.tscn").instantiate()
    root.add_child(scene)
    for i in 5: await physics_frame
    var g = scene.garage
    scene.set_physics_process(false)
    check(g.home and g.visible and g.frame.timers.size()==5,"garage on launch")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/garage.png")
    scene.hero.position = g.POINTS[4]
    press(KEY_E)
    g.tick()
    check(g.frame.variants[4]==0,"locked riveter")
    for slot in [0,1,3]:
        scene.hero.position = g.POINTS[slot]
        press(KEY_E)
        g.tick()
    check(g.frame.gun==1 and g.frame.variants[0] and g.frame.variants[1],"rack selection")
    check(g.frame.robots[2]==1000,"no attack outside melee range")
    scene.hero.position = Vector3(0,0,-4)
    g.tick()
    check(g.frame.robots[2]<1000 and g.frame.timers[3]==0,"auto hammer does not spend skill")
    press(KEY_C)
    g.tick()
    check(g.frame.cast and g.frame.timers[3]==5,"hammer skill during ordinary recovery")
    press(KEY_TAB)
    g.tick()
    check(g.frame.hits.size()==1,"automatic shot on switch")
    check(g.frame.gun==2 and g.frame.timers[3]>1 and g.frame.timers[4]==0,"independent weapons")
    var hp: int = g.frame.robots[2]
    var stick := InputEventJoypadButton.new()
    stick.button_index = JOY_BUTTON_RIGHT_STICK
    stick.pressed = true
    root.push_input(stick)
    g.tick()
    check(g.frame.charge==1 and g.frame.robots[2]==hp,"R3 begins charge")
    for i in 36: g.tick()
    check(g.frame.cast and g.frame.robots[2]==hp-420 and g.frame.timers[4]==4,"single charged shot")
    g.tick()
    check(g.frame.robots[2]==hp-455,"basic fire while ability recovers")
    press(KEY_Q)
    press(KEY_SHIFT)
    press(KEY_F)
    g.tick()
    check(g.frame.shield>0 and g.frame.pulse>0 and g.frame.dash_time>0 and Array(g.frame.timers).min()>0,"all five cooldowns")
    scene.hero.position = g.POINTS[5]
    press(KEY_E)
    check(not g.home and g.frame.gun==2 and g.frame.variants[3] and Array(g.frame.timers).max()==0,"deploy selected kit")
    for i in 500:
        g.tick()
        if g.frame.unlocked: break
    check(g.frame.unlocked and g.frame.kills>=3,"unlock in combat")
    press(KEY_R)
    scene.hero.position = g.POINTS[4]
    press(KEY_E)
    g.tick()
    check(g.home and g.frame.gun==3,"return and equip unlock")
    press(KEY_0)
    check(scene.training and not g.active,"legacy training")
    press(KEY_8)
    check(g.active and g.frame.gun==3,"reopen garage")
    quit(1 if failed else 0)
