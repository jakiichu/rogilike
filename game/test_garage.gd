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
    var path := "user://test_talents_%d.cfg" % OS.get_process_id()
    scene.garage.store.file = path
    root.add_child(scene)
    for i in 5: await physics_frame
    var g = scene.garage
    var menu = scene.pause_menu
    press(KEY_ESCAPE)
    await process_frame
    check(paused and menu.visible and menu.lobby.disabled,"escape opens lobby pause")
    press(KEY_ESCAPE)
    check(not paused and not menu.visible,"escape resumes")
    g.enter(false)
    press(KEY_ESCAPE)
    var frozen: int = g.frame.ticks
    press(KEY_F9)
    for i in 4: await physics_frame
    check(paused and g.frame.ticks==frozen and not menu.lobby.disabled,"pause freezes run and blocks shortcuts")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-pause.png")
    click(menu.resume)
    for i in 3: await physics_frame
    check(not paused and g.frame.ticks>frozen and not g.home,"resume same run")
    press(KEY_I)
    press(KEY_ESCAPE)
    check(not g.inventory.visible and not menu.visible,"inventory consumes escape")
    press(KEY_ESCAPE)
    await process_frame
    click(menu.lobby)
    check(not paused and not menu.visible and g.home,"pause returns to lobby")
    scene.set_physics_process(false)
    check(g.home and g.visible and g.frame.timers.size()==4,"garage on launch")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/garage.png")
    var inv = g.inventory
    press(KEY_T)
    var tree = inv.talents
    check(tree.visible and g.sim.talents().free==1,"new profile and talent shortcut")
    click(tree.nodes[1])
    check(g.sim.talents().free==1,"requires parent")
    click(tree.nodes[0])
    check(g.sim.talents().free==0 and g.frame.hp==120,"health talent")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-talents.png")
    var other := GarageSim.new()
    check(g.store.restore(other) and other.talents().mask==1,"restore from disk")
    click(tree.refund)
    check(g.sim.talents().mask==1,"refund confirmation")
    click(tree.refund)
    check(g.sim.talents().free==1 and g.frame.hp==100,"free refund")
    pad(JOY_BUTTON_B)
    pad(JOY_BUTTON_A)
    pad(JOY_BUTTON_DPAD_RIGHT)
    pad(JOY_BUTTON_A)
    g.tick()
    check(tree.visible and g.sim.talents().mask==8 and is_equal_approx(scene.hero.run_speed,scene.hero.SPEED*1.1),"controller buys sprint talent")
    click(tree.refund)
    click(tree.refund)
    pad(JOY_BUTTON_B)
    pad(JOY_BUTTON_B)
    check(not inv.visible,"back to garage")
    press(KEY_I)
    await process_frame
    check(inv.visible and inv.slots[4].has_focus(),"inventory anywhere")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-inventory.png")
    click(inv.slots[3])
    check(inv.choices[3].disabled,"locked riveter")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-choices.png")
    pad(JOY_BUTTON_B)
    click(inv.slots[0])
    pad(JOY_BUTTON_DPAD_DOWN)
    pad(JOY_BUTTON_A)
    check(g.frame.variants[0]==1,"controller selection")
    click(inv.slots[1])
    var motion := InputEventJoypadMotion.new()
    motion.axis = JOY_AXIS_LEFT_Y
    motion.axis_value = 1.0
    root.push_input(motion)
    check(inv.choices[1].has_focus(),"stick navigation")
    press(KEY_ENTER)
    click(inv.slots[3])
    click(inv.choices[1])
    check(g.frame.gun==1,"mouse equip")
    click(inv.slots[5])
    click(inv.choices[3])
    check(g.frame.belt[0]==3 and g.frame.belt[3]==0,"potion swap")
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
    pad(JOY_BUTTON_Y)
    g.tick()
    check(g.home and g.frame.gun==1 and g.frame.timers[3]>4,"no backup weapon")
    press(KEY_I)
    click(inv.slots[3])
    click(inv.choices[2])
    press(KEY_I)
    g.tick()
    check(g.frame.gun==2 and g.frame.hits.size()==1,"garage replaces hammer with rifle")
    var hp: int = g.frame.robots[2]
    var stick := InputEventJoypadButton.new()
    stick.button_index = JOY_BUTTON_RIGHT_STICK
    stick.pressed = true
    root.push_input(stick)
    g.tick()
    check(g.frame.charge==1 and g.frame.robots[2]==hp,"R3 begins charge")
    for i in 36: g.tick()
    check(g.frame.cast and g.frame.robots[2]==hp-420 and g.frame.timers[3]==4,"single charged shot")
    g.tick()
    check(g.frame.robots[2]==hp-455,"basic fire while ability recovers")
    press(KEY_Q)
    press(KEY_SHIFT)
    press(KEY_F)
    g.tick()
    check(g.frame.shield>0 and g.frame.pulse>0 and g.frame.dash_time>0 and Array(g.frame.timers).min()>0,"all four cooldowns")
    pad(JOY_BUTTON_START)
    check(inv.visible,"start opens inventory")
    click(inv.go)
    check(g.frame.phase_seconds==120 and g.timer.visible and not g.frame.evacuation and g.frame.remaining==4 and g.yard.warning.visible,"timed assault and hatch warning")
    check(g.yard.visible and scene.hero.arena_limit==60 and not scene.rails.collision_layer,"large yard enabled")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/foundry-yard.png")
    press(KEY_I)
    click(inv.slots[4])
    check(inv.visible and not inv.go.visible and not inv.picker.visible,"read only outside garage")
    press(KEY_ESCAPE)
    check(not g.home and g.frame.gun==2 and g.frame.variants.size()==3 and Array(g.frame.timers).max()==0,"deploy selected kit")
    press(KEY_TAB)
    pad(JOY_BUTTON_Y)
    check(g.active and not g.home and not g.sim.equip(3,0),"weapon locked during run")
    pad(JOY_BUTTON_DPAD_LEFT)
    g.tick()
    check(g.frame.buffs[3]>0 and scene.hero.run_speed>10,"equipped sprint potion")
    for i in 500:
        g.tick()
        if g.frame.kills>=6: break
    check(g.frame.points==2 and g.store.restore(other) and other.talents().total==2,"six kills award one saved point")
    check(g.frame.coins==g.frame.kills*5 and Array(g.frame.artifacts).max()==0,"kills only pay coins")
    check(g.sites.markers.size()==11,"eleven sites")
    scene.hero.position = g.sites.markers[0].position+Vector3.BACK*2
    g.tick()
    if DisplayServer.get_name()!="headless":
        scene.cam.follow(scene.hero,0)
        scene.cam.reset_physics_interpolation()
        scene.hero.reset_physics_interpolation()
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-chest.png")
    check(g.frame.nearby==0 and "25" in g.prompt.text,"price prompt")
    check("10%" in g.prompt.text,"common chest rare chance")
    var coins:int = g.frame.coins
    pad(JOY_BUTTON_Y)
    g.tick()
    check(g.frame.coins==coins-25 and not g.sites.markers[0].visible and g.notice_ticks>0,"controller buys artifact")
    press(KEY_E)
    g.tick()
    check(Array(g.frame.artifacts).reduce(func(a,b): return a+b,0)==1,"no second purchase")
    press(KEY_I)
    var artifact: int = g.frame.artifacts.find(1)
    var rarity: String = inv.RARITIES[inv.tiers[artifact]]
    check(rarity in inv.artifacts[artifact].text and rarity in g.prompt.text,"rarity in inventory and reward")
    check(artifact>=0 and "1 / 3" in inv.artifacts[artifact].text,"inventory shows artifact stack")
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-artifacts.png")
    press(KEY_ESCAPE)
    check(not g.sim.learn(0),"no spending in battle")
    check(g.frame.unlocked and g.frame.kills>=3,"unlock in combat")
    scene.hero.position = g.sites.markers[8].position+Vector3.BACK*2
    press(KEY_E)
    g.tick()
    check(g.frame.events[8]==4 and g.frame.elites!=0,"keyboard starts siren")
    check(not g.sim.choose_blueprint(0),"no blueprint before reward")
    var boss: Vector3 = g.sites.markers[10].position
    boss.y = 0
    g.frame = g.sim.step(boss,true,8)
    for i in 1800:
        if g.frame.events[10]<0: break
        g.frame = g.sim.step(boss,true,2)
    check(g.frame.has("plans") and g.frame.events[10]<0,"boss grants blueprint")
    if g.frame.has("plans"):
        pad(JOY_BUTTON_START)
        check(inv.picker.visible and inv.choices.size()==3,"three blueprint choices")
        if DisplayServer.get_name()!="headless":
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/tmp/goblin-blueprint.png")
        pad(JOY_BUTTON_B)
        press(KEY_ESCAPE)
        check(not inv.visible and g.frame.has("plans"),"defer blueprint")
        press(KEY_I)
        pad(JOY_BUTTON_DPAD_DOWN)
        pad(JOY_BUTTON_A)
        check(inv.main.visible and "Прошивка" in inv.weapon_name.text,"controller installs piercing shots")
        press(KEY_ESCAPE)
        g.frame = g.sim.step(boss,true,0)
        check(g.frame.blueprint==6 and not g.sim.choose_blueprint(0),"blueprint cannot be replaced")
    press(KEY_R)
    check(g.frame.blueprint==0,"blueprint resets")
    check(g.sites.markers.is_empty(),"return clears sites")
    check(Array(g.frame.artifacts).max()==0 and g.rewards.is_empty(),"return clears artifacts")
    press(KEY_E)
    click(inv.slots[3])
    check(not inv.choices[3].disabled,"unlocked after run")
    click(inv.choices[3])
    press(KEY_I)
    g.tick()
    check(g.home and g.frame.gun==3,"return and equip unlock")
    press(KEY_0)
    check(scene.training and not g.active,"legacy training")
    press(KEY_8)
    check(g.active and g.frame.gun==3,"reopen garage")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    quit(1 if failed else 0)
