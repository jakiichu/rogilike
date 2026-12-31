extends SceneTree

var failed := false

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func shot(path: String) -> void:
    if DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/"+path+".png")

func _initialize() -> void:
    run.call_deferred()

func pad(button: int) -> void:
    for down in [true,false]:
        var event := InputEventJoypadButton.new()
        event.button_index=button
        event.pressed=down
        root.push_input(event)
        await process_frame

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    var shop = scene.workshop
    var key := InputEventKey.new()
    key.pressed = true
    key.physical_keycode = KEY_7
    scene._unhandled_input(key)
    await physics_frame
    check(shop.visible and shop.slots[4].has_focus(),"open workshop")
    check(shop.gun_name()=="Палка" and shop.items[3]==0,"start with plain stick")
    shop.travel(0)
    for i in 150:
        await physics_frame
        if scene.fight.swing: break
    check(scene.fight.swing!=null and scene.arms.get_child(0).mesh==scene.held.stick,"visible melee attack")
    var arc = scene.fight.swing
    check(arc.visible and arc.get_parent()==scene.hero,"melee arc follows hero")
    for i in 3: await physics_frame
    await shot("gob-swing")
    var before: Vector3 = arc.global_position
    scene.hero.position += Vector3.RIGHT
    check(arc.global_position.is_equal_approx(before+Vector3.RIGHT),"slash travels with hero during hit")
    scene.hero.position -= Vector3.RIGHT
    for i in 10: await physics_frame
    check(not arc.visible,"slash fades between attacks")
    scene.open_workshop()
    shop.toggle_gun()
    check(shop.gun_name()=="Кувалда" and shop.run.preview(-1,-1).blast>0,"hammer")
    shop.toggle_gun()
    shop.toggle_gun()
    check(shop.run.preview(-1,-1).burst==1,"single shot")
    shop.toggle_gun()
    await shot("gob-bench-ui")
    await pad(JOY_BUTTON_DPAD_RIGHT)
    check(shop.slots[5].has_focus(),"pad navigation")
    await pad(JOY_BUTTON_DPAD_LEFT)
    await pad(JOY_BUTTON_A)
    check(shop.selected==4 and shop.slots[0].has_focus(),"pad selects destination")
    await pad(JOY_BUTTON_A)
    check(shop.items[0]==1,"pad installs part")
    await pad(JOY_BUTTON_DPAD_DOWN)
    await pad(JOY_BUTTON_DPAD_RIGHT)
    check(shop.slots[5].has_focus(),"second pocket")
    await pad(JOY_BUTTON_A)
    await pad(JOY_BUTTON_A)
    check(shop.run.preview(-1,-1).blast==10 and shop.run.preview(-1,-1).bounces==1,"assemble")
    shop.choose(6)
    await pad(JOY_BUTTON_A)
    check(shop.items[3]==5 and shop.items[6]==0,"install expander")
    shop.travel(0)
    var carried = shop.items
    for floor_id in 3:
        for i in 12: await physics_frame
        check(scene.hero.is_on_floor() and absf(scene.hero.global_position.y-floor_id*12)<0.1,"floor %d" % floor_id)
        if floor_id==1:
            check(scene.fight.state.level==2 and scene.fight.state.xp==10,"team level persists in lift")
            await shot("gob-deck")
            await pad(JOY_BUTTON_DPAD_DOWN)
            check(scene.fight.levels.compact,"defer point")
            await pad(JOY_BUTTON_DPAD_DOWN)
            await pad(JOY_BUTTON_DPAD_LEFT)
            for i in 3: await physics_frame
            check(scene.fight.state.perks.power==1,"pad spends point")
        if floor_id==2:
            check(scene.fight.state.perks.power==1 and scene.fight.state.level==3,"upgrade persists in lift")
        # Clear via injected slam to exercise transitions without depending on balance.
        scene.fight.step(scene.hero,60,500)
        scene.hero.position = scene.fight.EXIT
        for i in 4: await physics_frame
        check(shop.visible and shop.packing and shop.items.size()==10,"lift")
        check(shop.items.slice(0,7)==carried and shop.items[7]!=0,"manual pickup only")
        check(not shop.run.valid(7,2) and not shop.run.cycle_weapon(),"no direct equip or gun change")
        if floor_id==0:
            await shot("gob-return")
            var drop = shop.items[7]
            await pad(JOY_BUTTON_A)
            check(shop.slots[4].has_focus(),"suggest empty pocket")
            await pad(JOY_BUTTON_A)
            check(shop.items[4]==drop and shop.items[7]==0,"pack manually")
        else:
            shop.choose(7)
            shop.choose(4)
            check(shop.items[7]==carried[4],"swap leaves old part behind")
        carried = shop.items.slice(0,7)
        await pad(JOY_BUTTON_B)
        check(shop.elevator.has_focus(),"pad to elevator")
        var loss = shop.items[7]!=0 or shop.items[8]!=0
        await pad(JOY_BUTTON_A)
        if loss:
            check(shop.visible and shop.pending,"confirm losses")
            await pad(JOY_BUTTON_A)
    check(shop.visible and not shop.packing and shop.items==carried,"return with gun and pockets")
    shop.travel(1)
    for i in 4: await physics_frame
    check(scene.fight.state.level==1 and scene.fight.state.perks.spent==0,"reset run XP")
    check(scene.raiding and scene.foundry and scene.fight.state.robots.size()==48,"foundry")
    key.physical_keycode = KEY_R
    scene._unhandled_input(key)
    check(shop.visible and shop.items.size()==7,"retreat")
    shop.closed.emit()
    quit(1 if failed else 0)
