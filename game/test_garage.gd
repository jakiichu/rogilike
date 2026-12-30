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

func pad(code: int) -> void:
    for down in [true,false]:
        var event := InputEventJoypadButton.new()
        event.button_index = code
        event.pressed = down
        root.push_input(event)

func click(button: Button) -> void:
    for down in [true,false]:
        var event := InputEventMouseButton.new()
        event.position = button.get_global_rect().get_center()
        event.button_index = MOUSE_BUTTON_LEFT
        event.pressed = down
        root.push_input(event,true)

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
    var inv = g.inventory
    press(KEY_I)
    await process_frame
    check(inv.visible and inv.cells[0].has_focus(),"inventory anywhere")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-inventory.png")
    check(inv.cells[9].disabled,"locked riveter")
    pad(JOY_BUTTON_DPAD_RIGHT)
    pad(JOY_BUTTON_A)
    check(g.frame.variants[0]==1,"controller selection")
    var motion := InputEventJoypadMotion.new()
    motion.axis = JOY_AXIS_LEFT_Y
    motion.axis_value = 1.0
    root.push_input(motion)
    check(inv.cells[3].has_focus(),"stick navigation")
    press(KEY_ENTER)
    click(inv.cells[7])
    click(inv.cells[7])
    check(g.frame.gun==1,"mouse equip is idempotent")
    pad(JOY_BUTTON_B)
    check(not inv.visible and not g.buttons,"close without using skills")
    g.tick()
    check(g.frame.gun==1 and g.frame.variants[0] and g.frame.variants[1],"inventory selection")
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
    pad(JOY_BUTTON_START)
    check(inv.visible,"start opens inventory")
    click(inv.go)
    press(KEY_I)
    check(inv.visible and not inv.go.visible and inv.cells[0].disabled,"read only outside garage")
    press(KEY_ESCAPE)
    check(not g.home and g.frame.gun==2 and g.frame.variants[3] and Array(g.frame.timers).max()==0,"deploy selected kit")
    for i in 500:
        g.tick()
        if g.frame.unlocked: break
    check(g.frame.unlocked and g.frame.kills>=3,"unlock in combat")
    press(KEY_R)
    press(KEY_E)
    check(not inv.cells[9].disabled,"unlocked after run")
    click(inv.cells[9])
    press(KEY_I)
    g.tick()
    check(g.home and g.frame.gun==3,"return and equip unlock")
    press(KEY_0)
    check(scene.training and not g.active,"legacy training")
    press(KEY_8)
    check(g.active and g.frame.gun==3,"reopen garage")
    quit(1 if failed else 0)
