extends SceneTree

var failed := false

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func press(button: int) -> void:
    for down in [true,false]:
        var event := InputEventJoypadButton.new()
        event.device = 5
        event.button_index = button
        event.pressed = down
        root.push_input(event)

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    await physics_frame
    var pad = scene.controller
    for id in Input.get_connected_joypads():
        print("Godot pad ",id," ",Input.get_joy_name(id))
    check(pad.original_connected(PackedStringArray(["0005:28DE:1106.0010"])),"original Bluetooth ID")
    check(not pad.original_connected(PackedStringArray(["0003:28DE:11FF.0001","0003:28DE:1205.0002"])),"ignore virtual pad and Deck")
    check(pad.desktop and pad.enabled,"Steam Controller mode")
    press(JOY_BUTTON_LEFT_SHOULDER)
    check(scene.hero.jump_buffer>0 and not scene.hero.wants_dash,"native LB jumps")
    scene.hero.restart()
    press(JOY_BUTTON_RIGHT_SHOULDER)
    check(scene.hero.wants_dash and not scene.hero.jump_buffer,"native RB dashes")
    scene.hero.restart()
    for code in [KEY_CTRL,KEY_ALT]:
        var key := InputEventKey.new()
        key.physical_keycode = code
        key.pressed = true
        root.push_input(key)
        if code==KEY_CTRL:
            check(scene.hero.jump_buffer>0 and not scene.hero.wants_dash,"desktop LB jumps")
        else:
            check(scene.hero.wants_dash and not scene.hero.jump_buffer,"desktop RB dashes")
        key.pressed = false
        root.push_input(key)
        scene.hero.restart()
    press(JOY_BUTTON_A)
    check(scene.hero.jump_buffer>0,"A or left grip jumps")
    press(JOY_BUTTON_X)
    check(scene.hero.wants_dash,"X or right grip dashes")
    scene.hero.restart()
    press(JOY_BUTTON_PADDLE2)
    press(JOY_BUTTON_PADDLE1)
    check(scene.hero.jump_buffer>0 and scene.hero.wants_dash,"direct rear paddles")
    scene.hero.restart()
    press(JOY_BUTTON_START)
    press(JOY_BUTTON_A)
    check(scene.workshop.visible and scene.workshop.selected==4 and not scene.hero.jump_buffer,"workshop consumes A")
    press(JOY_BUTTON_B)
    press(JOY_BUTTON_B)
    check(not scene.workshop.visible,"back to game")
    var event := InputEventKey.new()
    event.keycode = KEY_ENTER
    event.pressed = true
    scene._unhandled_input(event)
    check(scene.hero.wants_dash,"desktop Enter")
    var mode := InputEventKey.new()
    mode.physical_keycode = KEY_5
    mode.pressed = true
    scene._unhandled_input(mode)
    scene.fight.step(scene.hero,60,500)
    for index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_MIDDLE]:
        var click := InputEventMouseButton.new()
        click.button_index = index
        click.pressed = true
        root.push_input(click)
    scene.fight.step(scene.hero,0,0)
    check(scene.fight.state.perks.vitality==1,"left pad scroll and click")
    pad.standard = true
    pad.next_scan = 0
    pad.refresh()
    pad.device = -1
    pad.select(Input.get_connected_joypads())
    check(not pad.dash_button(JOY_BUTTON_X) and pad.desktop_button(event)==-1,"standard input overrides auto detection")
    check(not pad.jump_button(JOY_BUTTON_A) and pad.jump_button(JOY_BUTTON_LEFT_SHOULDER),"regular controls preserved")
    quit(1 if failed else 0)
