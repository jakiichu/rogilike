extends Node3D

const RACKS := [Vector3(-6,0,-2),Vector3(-6,0,-7),Vector3(-6,0,-12),Vector3(6,0,-3),Vector3(6,0,-10)]
const GATE := Vector3(0,0,-15)
const TITLES := ["БОТИНКИ","ШТАНЫ","НАГРУДНИК"]
const ITEMS := [["Спринт","Турбосапоги"],["Шоковая волна","Подрыв"],["Барьер","Аптечка"],["Палка","Кувалда","Автомат","Заклёпочник"]]
const SKILLS := ["Круговой удар","Землетрясение","Мощный выстрел","Разрывной болт"]
const COLORS := ["5be3ff","a6e64a","ff9571","ffbe44","ffbe44","47ffbd"]
var inventory := preload("res://presentation/inventory.gd").new()
const District = preload("res://presentation/district.gd")
var fixed_yard := preload("res://presentation/foundry_yard.gd").new()
var yard := fixed_yard
var map_seed := -1
var starts_in_yard := false
var requested_seed := -1
var requested_yard := false
var sites := preload("res://presentation/run_sites.gd").new()
var radar := preload("res://presentation/yard_radar.gd").new()
var sim := GarageSim.new()
var store := preload("res://infrastructure/talent_store.gd").new()
var saved := true
var arena
var active := false
var home := true
var buttons := 0
var frame := {}
var cards := []
var prompt := Label.new()
const THREATS := ["Низкая","Умеренная","Высокая","Тяжёлая","Критическая","Экстрим"]
const HEAT := ["65efba","aee96c","ffdb68","ff994d","ff6356","ff4378"]
var timer := Label.new()
var guardian := preload("res://presentation/foundry_boss.gd").new()
var health := ColorRect.new()
var stages: Array[ColorRect] = []
var rewards: Array[Dictionary] = []
var notice_ticks := 0
var overlay := CanvasLayer.new()
var wearables := []
var walls := StaticBody3D.new()
var charge_light := MeshInstance3D.new()
var bubble := MeshInstance3D.new()

func sign_at(point: Vector3, title: String, tint: Color) -> void:
    var sign := Label3D.new()
    sign.text = title
    sign.modulate = tint
    sign.position = point
    sign.font_size = 56
    sign.outline_size = 12
    sign.pixel_size = 0.009 if title!="В ЦЕХ" else 0.016
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(sign)

func build(scene) -> void:
    arena = scene
    arena.add_child(yard)
    arena.add_child(sites)
    arena.add_child(guardian)
    guardian.build(arena)
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("scrap=") and arg.substr(6).is_valid_int():
            requested_seed = arg.substr(6).to_int() & 0xffffffff
            requested_yard = true
        elif arg.begins_with("seed=") and arg.substr(5).is_valid_int():
            requested_seed = arg.substr(5).to_int() & 0xffffffff
    saved = store.restore(sim)
    add_child(walls)
    walls.collision_layer = 0
    arena.block(walls,Vector3(0,2,-17.5),Vector3(20,5,0.6))
    var shell := [[Vector3(0,0.015,-4),Vector3(19.8,0.02,26),"273747"]]
    for j in range(-16,9,2):
        shell.append([Vector3(0,0.03,j),Vector3(19.6,0.01,0.035),"536878"])
    for j in range(12):
        shell.append([Vector3(0,0.18+j*0.32,-17.08),Vector3(5.2,0.28,0.15),"344c5b"])
    for j in range(-4,5):
        shell.append([Vector3(j*0.56,0.05,-16.3),Vector3(0.28,0.035,0.6),"ffb331"])
    for side in [-1,1]:
        arena.block(walls,Vector3(side*10,2,-4),Vector3(0.6,5,26))
        for j in range(3):
            shell.append([Vector3(side*7,4.35+j*0.32,-17.15),Vector3(6,0.23,0.48),"8b5434"])
        for x in [4.5,8.5]:
            shell.append([Vector3(side*x,2.6,-16.8),Vector3(0.45,5.2,0.6),"182635"])
            shell.append([Vector3(side*x,3.8,-16.45),Vector3(0.27,1.3,0.12),"ffb03d"])
    sign_at(GATE+Vector3.UP*2.6,"В ЦЕХ",Color("47ffbd"))
    for i in RACKS.size():
        var pos: Vector3 = RACKS[i]
        var side := signf(pos.x)
        var rack := pos+Vector3.RIGHT*side*1.95
        arena.block(walls,rack+Vector3.UP*1.35,Vector3(1.05,2.7,3.35))
        shell.append([rack+Vector3.UP*1.35,Vector3(0.7,2.7,3.2),"182635"])
        for y in [0.18,1.15,2.65]:
            shell.append([rack+Vector3.UP*y,Vector3(1.05,0.12,3.35),COLORS[i]])
        for z in [-1,0,1]:
            shell.append([rack+Vector3(-side*0.38,1.9,z),Vector3(0.26,0.85,0.57),"536678"])
            shell.append([rack+Vector3(-side*0.53,1.9,z),Vector3(0.12,0.25,0.37),COLORS[i]])
    for side in [-1,1]:
        shell.append([Vector3(side*3,2,-17),Vector3(0.6,4,0.8),"ffa336"])
        shell.append([Vector3(side*2.65,2,-16.9),Vector3(0.13,4,0.6),"47ffbd"])
        shell.append([Vector3(side*10,2,-4),Vector3(0.6,4,26),"223447"])
        for z in range(-16,10,4):
            shell.append([Vector3(side*9.7,2.5,z),Vector3(0.7,5,0.6),"465769"])
            shell.append([Vector3(side*9.3,3.7,z),Vector3(0.14,0.6,0.7),"ffc442"])
        for z in range(-14,6,2):
            shell.append([Vector3(side*2,0.04,z),Vector3(0.11,0.04,1.4),"e0a244"])
    shell.append([Vector3(0,4.2,-17),Vector3(6.6,0.5,0.8),"ffa336"])
    shell.append([Vector3(0,2.2,-17.5),Vector3(20,4.4,0.6),"1c2938"])
    arena.place(self,arena.model(shell))
    sign_at(Vector3(0,3,-6),"МАНЕКЕН",Color.WHITE)
    arena.add_child(overlay)
    inventory.theme = arena.ui_theme
    prompt.theme = arena.ui_theme
    for i in 4:
        var card := Label.new()
        card.theme = arena.ui_theme
        card.position = Vector2(185+i*230,618)
        card.size = Vector2(220,84)
        card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        var style := StyleBoxFlat.new()
        style.bg_color = Color("101e2af5")
        style.border_color = Color(COLORS[i])
        style.border_width_top = 4
        style.set_corner_radius_all(5)
        card.add_theme_stylebox_override("normal",style)
        overlay.add_child(card)
        cards.append(card)
    timer.theme = arena.ui_theme
    timer.position = Vector2(544,16)
    timer.size = Vector2(300,78)
    timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    timer.add_theme_font_size_override("font_size",18)
    var panel := StyleBoxFlat.new()
    panel.bg_color = Color("101e2af5")
    panel.content_margin_top = 5
    panel.set_corner_radius_all(7)
    timer.add_theme_stylebox_override("normal",panel)
    overlay.add_child(timer)
    for i in THREATS.size():
        var bar := ColorRect.new()
        bar.position = Vector2(10+47*i,65)
        bar.size = Vector2(44,4)
        timer.add_child(bar)
        stages.append(bar)
    health.position = Vector2(10,64)
    health.size = Vector2(280,7)
    timer.add_child(health)
    prompt.position = Vector2(0,546)
    prompt.size.x = 1280
    prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    prompt.add_theme_font_size_override("font_size",21)
    prompt.add_theme_constant_override("outline_size",8)
    overlay.add_child(prompt)
    radar.position = Vector2(1168,112)
    radar.garage = self
    radar.hide()
    overlay.add_child(radar)
    overlay.add_child(inventory)
    inventory.build(self)
    inventory.equipped.connect(equip)
    inventory.dismissed.connect(inventory.close)
    inventory.random_depart.connect(func():
        inventory.close()
        enter(false,randi()))
    inventory.depart.connect(func():
        inventory.close()
        enter(false))
    bubble.mesh = SphereMesh.new()
    bubble.scale = Vector3.ONE*2.6
    bubble.position.y = 1
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color = Color("50eaff44")
    bubble.material_override = mat
    arena.hero.add_child(bubble)
    charge_light.mesh = SphereMesh.new()
    var glow := StandardMaterial3D.new()
    glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    glow.albedo_color = Color("7dfaff")
    charge_light.material_override = glow
    charge_light.position = Vector3(0,1.15,0)
    arena.arms.add_child(charge_light)
    charge_light.hide()
    hide()
    bubble.hide()
    overlay.hide()

func restore_floor() -> void:
    guardian.hide()
    sites.reset()
    yard.activate(false)
    if yard!=fixed_yard:
        yard.queue_free()
        yard = fixed_yard
    arena.base_floor.show()
    arena.base_floor.collision_layer = 1

func enter(lobby: bool, generation := -1, replay_yard := false) -> void:
    active = true
    home = lobby
    buttons = 0
    frame = {}
    rewards.clear()
    notice_ticks = 0
    var plan := {}
    if home:
        sim.enter(true,0)
    else:
        starts_in_yard = generation<0 or replay_yard
        map_seed = randi() if generation<0 else generation
        if starts_in_yard: sim.enter(false,map_seed)
        else: plan = sim.explore(map_seed)
    load_floor(plan)
    tick()

func load_floor(plan: Dictionary) -> void:
    restore_floor()
    if not home:
        arena.base_floor.hide()
        arena.base_floor.collision_layer = 0
    if not plan.is_empty():
        var district := District.new()
        arena.add_child(district)
        district.build_map(arena,sim,plan)
        yard = district
    arena.training = false
    arena.playing = true
    arena.upgraded = false
    if not home and yard==fixed_yard:
        if not yard.pads.is_empty():
            yard.queue_free()
            fixed_yard = preload("res://presentation/foundry_yard.gd").new()
            yard = fixed_yard
            arena.add_child(yard)
        yard.build(arena,sim)
    yard.activate(not home)
    if not home: sites.build(arena,yard,sim)
    radar.visible = not home
    arena.cam.environment.fog_density = 0.009 if home else 0.003
    arena.fight.yard = null if home else yard
    arena.reset()
    if not home:
        arena.rails.hide()
        arena.rails.collision_layer = 0
        arena.combat_border.hide()
        arena.hero.arena_limit = yard.limit
    walls.collision_layer = 1 if home else 0
    visible = home
    overlay.show()
    arena.fight.message.get_parent().get_parent().hide()
    if not home and yard==fixed_yard and yard.destination.z>0:
        arena.cam.yaw = PI
        arena.last_yaw = PI
        arena.hero.rotation.y = PI
        arena.hero.facing = Vector3.BACK
    arena.cam.pitch = 0.23 if not home and yard==fixed_yard else 0.43
    arena.cam.follow(arena.hero,0)
    arena.cam.reset_physics_interpolation()
    arena.hero.reset_physics_interpolation()

func leave() -> void:
    active = false
    restore_floor()
    arena.fight.yard = null
    arena.cam.environment.fog_density = 0.009
    walls.collision_layer = 0
    hide()
    overlay.hide()
    charge_light.hide()
    for item in wearables: item.hide()
    bubble.hide()
    arena.fight.message.get_parent().get_parent().show()

func at_gate() -> bool:
    return home and arena.hero.position.distance_to(GATE)<2.35

func equip(slot: int, variant: int) -> void:
    if sim.equip(slot,variant):
        if slot<3: frame.variants[slot] = variant
        elif slot==4: frame.head = variant
        elif slot>=5:
            var belt: PackedByteArray = frame.belt
            belt[belt.find(variant)] = belt[slot-5]
            belt[slot-5] = variant
            frame.belt = belt
        if slot==3 and variant!=frame.gun:
            frame.gun = variant
            frame.timers[3] = 0
            charge_light.hide()
            arena.arms.get_child(0).mesh = arena.held[arena.fight.KINDS[variant]]
            frame.charge = 0
            if arena.fight.swing: arena.fight.swing.stop()
        inventory.refresh(frame)
        render()

func learn(id: int) -> void:
    if not sim.learn(id): return
    var profile := sim.talents()
    saved = store.save(profile)
    frame.max_hp = profile.max_hp
    frame.hp = profile.max_hp
    frame.free = profile.free
    render()

func open_inventory() -> void:
    buttons = 0
    inventory.open(self)

func command(event: InputEvent) -> bool:
    if not event.is_pressed() or event.is_echo(): return false
    var pad = arena.controller
    var key := -1
    if event is InputEventKey:
        key = event.physical_keycode if event.physical_keycode else event.keycode
        if pad.desktop:
            key = {KEY_PAGEUP:KEY_I if home else KEY_C,KEY_PAGEDOWN:KEY_TAB,KEY_ENTER:KEY_F,KEY_SPACE:KEY_Q,KEY_ALT:KEY_SHIFT}.get(key,key)
    elif event is InputEventJoypadButton:
        var grips: bool = pad.enabled and not pad.desktop
        var map := {JOY_BUTTON_RIGHT_SHOULDER:KEY_SHIFT,JOY_BUTTON_B:KEY_Q,JOY_BUTTON_Y:KEY_TAB,JOY_BUTTON_BACK:KEY_R}
        map[JOY_BUTTON_START] = KEY_I
        map[JOY_BUTTON_RIGHT_STICK if grips else JOY_BUTTON_A] = KEY_F
        map[JOY_BUTTON_LEFT_STICK if grips else JOY_BUTTON_RIGHT_STICK] = KEY_C
        if grips: map[JOY_BUTTON_X] = KEY_SHIFT
        else: map[JOY_BUTTON_X] = KEY_E if at_gate() else KEY_C
        key = map.get(event.button_index,-1)
    elif pad.desktop and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
        key = KEY_C if home else KEY_I
    elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        return true
    var direction := [KEY_1,KEY_2,KEY_3,KEY_4].find(key)
    if event is InputEventJoypadButton:
        direction = [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN].find(event.button_index)
    if direction>=0:
        buttons |= 64<<direction
        return true
    match key:
        KEY_SHIFT: buttons |= 1
        KEY_Q: buttons |= 2
        KEY_F: buttons |= 4
        KEY_TAB:
            if not home: buttons |= 8
        KEY_F8: enter(false)
        KEY_F9: enter(false,randi())
        KEY_F10:
            if map_seed>=0: enter(false,map_seed,starts_in_yard)
        KEY_T:
            if home:
                open_inventory()
                inventory.open_talents()
        KEY_I: open_inventory()
        KEY_E:
            if not home: buttons |= 8
            elif at_gate(): enter(false)
            else: open_inventory()
        KEY_R: enter(true)
        KEY_C: buttons |= 32
        _: return false
    return true

func tick() -> void:
    var hero = arena.hero
    var fight = arena.fight
    if home:
        hero.position.x = clampf(hero.position.x,-9.1,9.1)
        hero.position.z = clampf(hero.position.z,-16.5,8)
    var previous: int = frame.get("gun",-1)
    var points: int = frame.get("points",0)
    var pos: Vector3 = hero.position
    if not home: pos.y = maxf(0,pos.y-yard.elevation(pos.z,pos.x))
    var old_events: PackedInt32Array = frame.get("events",PackedInt32Array())
    var old_stacks: PackedByteArray = frame.get("artifacts",PackedByteArray())
    var fighting: bool = frame.get("boss_index",-1)>=0
    var room: int = frame.get("capacity_left",0)
    frame = sim.step(pos,hero.dashed_this_tick,buttons)
    if frame.has("next_map"):
        load_floor(frame.next_map)
        old_events = PackedInt32Array()
        rewards.clear()
        rewards.append({"text":"Этаж %d / %d    •    Сборка сохранена    •    %d ОЗ    •    %d мон." % [frame.floor,frame.floors,frame.hp,frame.coins],"color":Color("50ffc0")})
        notice_ticks = 150
    if fighting and frame.boss_index<0 and frame.hp>0:
        rewards.push_front({"text":"Клепатор уничтожен    •    Вернись к выходу","color":Color("50ffc0")})
        notice_ticks = 180
    for i in old_events.size():
        if old_events[i]==0 and frame.events[i]>0:
            rewards.append({"text":"Сирена включена    •    Уничтожь отряд со звёздами"})
        elif old_events[i]>0 and frame.events[i]<0 and frame.hp>0:
            var amount := mini(room,sites.sites[i].reward)
            room -= amount
            var reward := "Отряд уничтожен"
            if amount: reward += "    •    Артефакты ×%d" % amount
            if sites.sites[i].blueprint: reward += "    +    Чертёж в инвентаре"
            rewards.append({"text":reward})
    for i in old_stacks.size():
        var count: int = frame.artifacts[i]
        if count>old_stacks[i]:
            var tier: int = inventory.tiers[i]
            var message := "%s    •    %s   ×%d    •    %s" % [inventory.RARITIES[tier],inventory.ARTIFACT_NAMES[i],count,inventory.artifact_effect(i,count)]
            rewards.append({"text":message,"color":inventory.TINTS[tier]})
    if notice_ticks>0:
        notice_ticks -= 1
        if not notice_ticks: rewards.pop_front()
    if not rewards.is_empty() and not notice_ticks: notice_ticks = 145
    if frame.has("explosions"):
        for point in frame.explosions: fight.splash(point,frame.blast_radius)
    if not home:
        sites.refresh(frame)
        yard.launch(hero)
        yard.signal_hatch(frame.hatch,frame.ticks)
        if yard==fixed_yard: yard.update_press(frame.ticks,frame.generator)
        radar.queue_redraw()
    buttons = 0
    if points>0 and frame.points>points: saved = store.save(sim.talents())
    hero.run_speed = hero.SPEED*frame.speed*(1.4 if frame.buffs[3]>0 else 1.0)
    if frame.dash_time>0:
        hero.dash_left = frame.dash_time
        hero.velocity.y = 0
    if frame.pulse>0: arena.show_impact(frame.pulse,0)
    bubble.visible = frame.shield>0
    for i in mini(wearables.size(),3): wearables[i].visible = frame.variants[i]!=0
    if previous!=frame.gun:
        if fight.swing: fight.swing.stop()
    fight.melee = frame.gun<2
    arena.arms.get_child(0).mesh = arena.held[fight.KINDS[frame.gun]]
    fight.present(hero,arena.cam.yaw,frame)
    charge_light.visible = frame.charge>0
    charge_light.scale = Vector3.ONE*(0.15+0.65*(1.0-frame.charge))
    if frame.cast:
        if frame.gun<2:
            fight.slash(hero,hero.global_position,5.0 if frame.gun==0 else 3.8,true)
            fight.splash(hero.position,5.0 if frame.gun==0 else 3.8)
        else:
            frame.target = fight.hit_point(frame.target)
            fight.trace(hero.position+Vector3.UP,frame.target,0.0 if frame.gun==2 else 5.0)
            fight.splash(frame.target,0.8)
    if home: fight.banner.text = ""
    else:
        guardian.refresh(fight,hero,frame)
        fight.exit_marker.visible = frame.evacuation
        if frame.evacuation:
            fight.exit_marker.get_child(0).text = "ЭТАЖ %d" % (frame.floor+1) if frame.floor<frame.floors else "ЭВАКУАЦИЯ"
    if fight.finished: fight.banner.text = ("Эвакуация успешна!" if frame.complete else "Гоблин погиб") + "   •   R / Back   В гараж"
    render()

func render() -> void:
    var pad = arena.controller
    var grips: bool = pad.enabled and not pad.desktop
    var skill := "L3" if grips else "R3"
    if pad.desktop: skill = "Л. пад" if home else "X"
    var keys := ["RB","B","A",skill]
    if grips: keys[2] = "R3"
    if pad.playstation: keys = ["R1","○","×",skill]
    for i in 4:
        var time: float = frame.timers[i]
        var title: String = ITEMS[i][frame.variants[i] if i<3 else frame.gun]
        var action: String = ["Shift","Q","F","C"][i]+" / "+keys[i]
        var status := "%.2f с" % time if time>0 else "ГОТОВО"
        if i==2 and frame.shield>0: status = "ЩИТ %.1f с" % frame.shield
        if i==3 and frame.charge>0: status = "ЗАРЯД %d%%" % roundi((1.0-frame.charge)*100)
        var label: String = TITLES[i] if i<3 else title
        if i==3: title = SKILLS[frame.gun]
        cards[i].text = action+"    "+label+"\n"+title+"\n"+status
        cards[i].self_modulate = Color("83ffdc") if i==3 else Color.WHITE
    var menu := "Options" if pad.playstation else "Start"
    if pad.desktop: menu = "X" if home else "Л. пад"
    var hint := ""
    if home:
        hint = "I / "+menu+"   Инвентарь     •     F8   Свалка    •    F9   Район"
        if at_gate():
            var gate := "E" if pad.enabled else ("E / □" if pad.playstation else "E / X")
            hint = gate+"   Начать выезд     •     I / "+menu+"   Инвентарь"
    elif not arena.fight.finished: hint = "I / "+menu+"   Инвентарь"
    if not home and frame.nearby>=0 and not arena.fight.finished:
        hint = sites.hint(frame,"E / △" if pad.playstation else "E / Y")
    var at_exit: bool = not home and frame.at_exit and not arena.fight.finished
    if at_exit:
        if frame.evacuation:
            hint = "E / △" if pad.playstation else "E / Y"
            hint += "   На этаж %d   •   Сборка и ОЗ сохранятся" % (frame.floor+1) if frame.floor<frame.floors else "   Эвакуироваться"
        elif frame.boss_index>=0: hint = "Уничтожь Клепатора"
        elif sites.active: hint = "Сначала закончи активные сирены"
        else: hint = ("E / △" if pad.playstation else "E / Y")+"   Запустить генератор   •   Вызвать Клепатора"
    var show_reward: bool = notice_ticks>0 and not at_exit and (home or frame.nearby<0)
    prompt.text = rewards[0].text if show_reward else hint
    prompt.modulate = rewards[0].get("color",Color("ffcf78")) if show_reward else Color.WHITE
    if frame.has("boss") and frame.boss.left>0 and not arena.fight.finished:
        prompt.text = ("Удар по земле" if frame.boss.slam else "Обстрел")+"   •   %.1f с   •   Рывок или прыжок" % (frame.boss.left/60.0)
        prompt.modulate = Color("ffcf78")
    var info := "ГАРАЖ   /   01     •     0   Полигон"
    timer.visible = not home
    if not home:
        var level: int = frame.group-1
        var seconds: int = int(frame.ticks/60)
        var next: int = frame.phase_seconds
        timer.text = "%02d:%02d    •    %s" % [int(seconds/60),seconds%60,THREATS[level]]
        timer.text += "\nРост угрозы через %d:%02d" % [int(next/60),next%60] if next else "\nМаксимальная угроза"
        timer.add_theme_color_override("font_color",Color(HEAT[level]))
        for i in stages.size():
            stages[i].color = Color(HEAT[i]) if i<=level else Color("374959")
        health.visible = frame.boss_index>=0
        if frame.generator:
            for bar in stages: bar.hide()
            if health.visible:
                var b: Dictionary = frame.boss
                var hot: bool = b.hp*2<=b.max_hp
                health.size.x = 280.0*b.hp/b.max_hp
                health.color = Color("ff5340" if hot else "ffb447")
                timer.add_theme_color_override("font_color",health.color)
                timer.text = "%02d:%02d    •    КЛЕПАТОР" % [int(seconds/60),seconds%60]
                timer.text += "\n%s%d / %d ОЗ" % ["Перегрев   " if hot else "",b.hp,b.max_hp]
            else: timer.text = "%02d:%02d\nКлепатор уничтожен" % [int(seconds/60),seconds%60]
        else:
            for bar in stages: bar.show()
        info = "%s   •   Врагов %d" % [yard.player_sector(arena.hero.position),frame.remaining]
        if frame.evacuation: info += "   •   Выход открыт"
        elif not frame.generator: info += "   •   Генератор %d м" % roundi(yard.destination.distance_to(arena.hero.position))
        info += "\nЭтаж %d / %d    •    Seed %d    •    F10 заново" % [frame.floor,frame.floors,map_seed]
        info += "\nМонеты   %d    •    Убито %d    •    R / Back   В гараж" % [frame.coins,frame.kills]
        if sites.active: info += "\nСирены · врагов осталось"+sites.active
    info += "\nАвтоатака     C / "+skill+"   Навык оружия"
    info += "\nОЗ %d    •    %s" % [frame.hp,"Заклёпочник открыт" if frame.unlocked else "До открытия Заклёпочника   %d / 3" % mini(3,frame.kills)]
    info += "\nТаланты   •   %d очк." % frame.free + ("     T   Древо" if home else "     •   В гараже")
    if frame.has("plans") and frame.hp>0:
        info += "\nЧЕРТЁЖ   •   I / "+menu+"   Выбрать переделку"
    elif frame.blueprint>1:
        info += "\nЧертёж   •   "+inventory.PLAN_NAMES[frame.blueprint]
    if not saved: info += "   •   Ошибка сохранения"
    var belt_line := ""
    for i in 4:
        var id: int = frame.belt[i]
        var status := "✓"
        if frame.buffs[id]>0: status = "+%d" % ceili(frame.buffs[id])
        elif frame.potion_cd[id]>0: status = str(ceili(frame.potion_cd[id]))
        belt_line += "%s%d %s %s   " % [inventory.DIR[i],i+1,inventory.POTIONS[id],status]
    arena.hud.text = info+"\n"+belt_line
