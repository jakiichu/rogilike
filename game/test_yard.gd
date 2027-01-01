extends SceneTree

var failed := false

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func walk(hero,goal: Vector2) -> void:
    for i in 480:
        var delta := goal-Vector2(hero.position.x,hero.position.z)
        if delta.length()<0.25: return
        await physics_frame
        hero.simulate(1.0/60,Vector3(delta.x,0,delta.y).normalized())
    check(false,"route to %s blocked at %s" % [goal,hero.position])

func run() -> void:
    var scene = load("res://garage.tscn").instantiate()
    var g = scene.garage
    g.store.file = "user://test_yard_%d.cfg" % OS.get_process_id()
    root.add_child(scene)
    await physics_frame
    scene.set_physics_process(false)
    g.enter(false,0,true)
    var hero = scene.hero
    var first_plan = g.sim.scrapyard_plan()
    var first_sites = g.sim.sites()
    var event := InputEventKey.new()
    event.pressed = true
    event.physical_keycode = KEY_F8
    root.push_input(event)
    check(g.starts_in_yard and g.map_seed>=0 and g.yard.visible,"F8 rolls a scrap yard")
    var current = g.sim.scrapyard_plan()
    var loot = g.sim.sites()
    event.physical_keycode = KEY_F10
    root.push_input(event)
    check(g.sim.scrapyard_plan()==current and g.sim.sites()==loot and g.frame.floor==1,"F10 repeats scrap geometry and loot")
    for seed_id in [0,3,5,8,9,47]:
        g.enter(false,seed_id,true)
        await physics_frame
        var side_z := signf(g.yard.destination.z)
        var lane: float = g.yard.lanes.x if side_z<0 else g.yard.lanes.y
        await walk(hero,Vector2(0,side_z*17))
        await walk(hero,Vector2(lane,side_z*21))
        await walk(hero,Vector2(lane,side_z*28))
        await walk(hero,Vector2(0,side_z*33))
        await walk(hero,Vector2(0,side_z*52))
        g.tick()
        check(hero.is_on_floor() and g.frame.at_exit,"walk to generator %d"%seed_id)
        check(g.sites.markers[6].position.z==-44*g.yard.rail,"crane chest follows bridge %d"%seed_id)
    g.enter(false,0,true)
    check(g.sim.scrapyard_plan()==first_plan and g.sim.sites()==first_sites,"restore seed after rebuilds")
    for layout_seed in [0,3]:
        g.enter(false,layout_seed,true)
        var rail: float = g.yard.rail
        for side in [-1,1]:
            hero.restart()
            await walk(hero,Vector2(side*36,0))
            await walk(hero,Vector2(side*36,-13))
            await walk(hero,Vector2(side*52,-13))
            await walk(hero,Vector2(side*52,0))
            check(absf(hero.position.y-(7 if side<0 else -6))<0.12,"hangar and tunnel floors %d"%side)
            if side<0:
                await walk(hero,Vector2(-52,-44*rail))
                check(hero.position.distance_to(g.sites.markers[6].position)<2,"walk from hangar to crane chest")
            else:
                check(hero.position.distance_to(g.sites.markers[7].position)<3,"lower chest in tunnel")
        hero.restart()
        await walk(hero,Vector2(-21,-4*rail))
        for i in 128:
            g.yard.launch(hero)
            await physics_frame
            hero.simulate(1.0/60,Vector3.ZERO)
        check(hero.is_on_floor() and hero.position.x < -43 and hero.position.y>=12.9,"diagonal launcher to rail bridge %s"%hero.position)
        await walk(hero,Vector2(-51,-44*rail))
        check(hero.position.distance_to(g.sites.markers[6].position)<2,"shortcut to crane chest")
        hero.restart()
        for i in 180:
            await physics_frame
            hero.simulate(1.0/60,Vector3(-20,0,3.5*rail).normalized())
            g.yard.launch(hero)
            if hero.velocity.y>30: break
        for i in 115:
            await physics_frame
            hero.simulate(1.0/60,Vector3.ZERO)
        check(hero.is_on_floor() and absf(hero.position.y-15.325)<0.1,"land on hangar roof %s"%hero.position)
        await walk(hero,Vector2(-57,-6*rail))
        await walk(hero,Vector2(-57,-26*rail))
        check(hero.is_on_floor() and absf(hero.position.y-15.325)<0.1,"pipe crossing above railway")
        await walk(hero,Vector2(-51,-44*rail))
        check(hero.position.distance_to(g.sites.markers[6].position)<2,"drop from pipes to crane chest")
        hero.restart()
    g.enter(false,0,true)
    var roof_drone: int = scene.fight.robots.find_custom(func(body): return body.visible and body.mesh==scene.fight.drone_mesh)
    var walker_on_roof := false
    var dive_on_roof := false
    hero.position = Vector3(-53,15.325,-6)
    for tick in 1050:
        g.frame = g.sim.step(Vector3(-53,8.325,-6),true,0)
        scene.fight.present(hero,0,g.frame)
        if roof_drone>=0 and scene.fight.warnings[roof_drone].visible:
            dive_on_roof = absf(scene.fight.warnings[roof_drone].position.y-15.415)<0.05 and scene.fight.robots[roof_drone].position.y>15.3
        for body in scene.fight.robots:
            if body.visible and body.mesh==scene.fight.walker_mesh and body.position.distance_to(hero.position)<3:
                walker_on_roof = true
        if dive_on_roof and walker_on_roof: break
    check(dive_on_roof,"dive warning follows the roof surface")
    check(walker_on_roof,"walker reaches hero on hangar roof")
    hero.restart()
    for map_seed in [-1,1234]:
        g.enter(false,map_seed)
        var fight = scene.fight
        if map_seed>=0:
            var over_gap := Vector3(12,0,12)
            check(g.yard.elevation(over_gap.z,over_gap.x)<-10 and g.yard.flight_height(over_gap)>0,"fly over void")
        var drone: int = fight.robots.find_custom(func(body): return body.visible and body.mesh==fight.drone_mesh)
        check(drone>=0,"opening drone %d" % map_seed)
        if drone<0: continue
        for i in 180:
            g.tick()
            if fight.warnings[drone].visible: break
        check(fight.warnings[drone].visible and fight.robots[drone].position.y>2 and "Дрон" in fight.banner.text,"airborne warning %d" % map_seed)
        if DisplayServer.get_name()!="headless":
            scene.cam.follow(hero,0)
            scene.cam.reset_physics_interpolation()
            hero.reset_physics_interpolation()
            for j in 3: await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/tmp/goblin-drone%d.png" % map_seed)
        for i in 42: g.tick()
        check(not fight.warnings[drone].visible and fight.robots[drone].position.y<0.1,"drone landed %d" % map_seed)
    g.enter(false)
    for i in 2000:
        g.frame = g.sim.step(Vector3.ZERO,true,2|32)
        if g.frame.plasma.size()==15: break
    scene.fight.present(hero,0,g.frame)
    var shooter: int = scene.fight.robots.find_custom(func(body): return body.visible and body.mesh==scene.fight.shooter_mesh)
    check(shooter>=0 and scene.fight.bolts[2].visible and scene.fight.targets[2].visible,"shooter fires three visible plasma shots")
    if shooter>=0:
        for i in 38: g.frame = g.sim.step(Vector3.ZERO,true,0)
        scene.fight.present(hero,0,g.frame)
        check(scene.fight.robots[shooter].position.y<0.1 and not scene.fight.bolts[0].visible,"shooter lands and plasma clears")
    g.enter(false)
    var armor_seen := false
    var turbo_seen := false
    for i in 2000:
        g.frame = g.sim.step(Vector3.ZERO,true,2|32)
        var traits: PackedFloat32Array = g.frame.enemy_traits
        for t in range(0,traits.size(),scene.fight.TRAIT_STRIDE):
            var slot: int = t/scene.fight.TRAIT_STRIDE
            if traits[t]==0 or g.frame.robots[slot*8+2]<=0: continue
            scene.fight.present(hero,0,g.frame)
            var title: String = scene.fight.labels[slot].text
            armor_seen = armor_seen or "БРОНЯ" in title
            turbo_seen = turbo_seen or "ТУРБО" in title
        if armor_seen and turbo_seen: break
    check(armor_seen and turbo_seen,"both elite modifiers shown on reinforcements")
    g.enter(false,0,true)
    for side in [-1,1]:
        hero.restart()
        var direction := Vector3(0,0,side)
        for i in 255:
            await physics_frame
            hero.simulate(1.0/60,direction)
        check(hero.is_on_floor() and absf(hero.position.y-6)<0.1 and hero.position.z*side>36,"climb ramp %d" % side)
        for i in 200:
            await physics_frame
            hero.simulate(1.0/60,-direction)
        check(hero.is_on_floor() and hero.position.y<0.1,"descend ramp %d" % side)
        hero.restart()
        hero.position = Vector3(26,0,10*side)
        var peak := 0.0
        for i in 90:
            await physics_frame
            hero.simulate(1.0/60,direction)
            g.yard.launch(hero)
            peak = maxf(peak,hero.position.y)
        check(peak>9 and hero.position.z*side>32 and hero.is_on_floor(),"launch and land %d" % side)
    g.enter(true)
    check(not g.yard.collision_layer and not g.radar.visible and scene.rails.collision_layer==1,"restore garage")
    g.enter(false)
    check(g.yard.visible and g.radar.visible and scene.fight.yard==g.yard,"re-enter yard")
    for seed_value in [-1,1234]:
        g.enter(false,seed_value)
        hero.position = g.yard.destination
        var pos: Vector3 = hero.position
        pos.y = 0
        g.frame = g.sim.step(pos,true,0)
        check(g.frame.at_exit and not g.frame.evacuation and g.guardian.station.visible,"generator at exit %d" % seed_value)
        for i in 7200: g.frame = g.sim.step(pos,true,0)
        g.render()
        check(g.frame.group==2 and "02:00" in g.timer.text,"threat rises %d" % seed_value)
        g.buttons = 8
        g.tick()
        check(g.guardian.machine.visible and g.health.visible and g.frame.boss.max_hp==2700,"summon boss %d" % seed_value)
        for i in 64: g.frame = g.sim.step(pos,true,0)
        g.tick()
        check(g.guardian.boundary.visible and g.frame.hatch==Vector2.ZERO,"boss telegraph %d" % seed_value)
        if DisplayServer.get_name()!="headless":
            scene.cam.follow(hero,0)
            scene.cam.reset_physics_interpolation()
            hero.reset_physics_interpolation()
            for j in 3: await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/tmp/goblin-boss%d.png" % seed_value)
        for i in 3000:
            g.frame = g.sim.step(pos,true,2|32)
            if g.frame.evacuation: break
        check(g.frame.evacuation and not g.frame.complete,"defeat opens exit %d" % seed_value)
        var first_ticks: int = g.frame.ticks
        var carried: int = g.frame.coins
        for floor_id in [2,3]:
            g.buttons = 8
            g.tick()
            check(g.frame.floor==floor_id and not scene.fight.finished and not g.frame.generator,"next floor %d" % floor_id)
            check(g.yard!=g.fixed_yard and hero.position==Vector3.ZERO and g.frame.coins==carried and g.frame.ticks==first_ticks,"new layout and carried progress")
            check(g.frame.events.count(0)==11 and g.sites.markers.size()==11,"fresh sites")
            await physics_frame
            hero.position = g.yard.destination
            pos = hero.position
            pos.y = 0
            g.frame = g.sim.step(pos,true,8)
            for i in 3000:
                g.frame = g.sim.step(pos,true,2|32)
                if g.frame.evacuation: break
            check(g.frame.evacuation,"next boss defeated")
            first_ticks = g.frame.ticks
            carried = g.frame.coins
        g.buttons = 8
        g.tick()
        check(g.frame.complete and scene.fight.finished,"final evacuation %d" % seed_value)
    quit(1 if failed else 0)
