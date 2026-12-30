extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    var duo = scene.coop
    var host: bool = duo.lan.hosting
    if host:
        if not scene.multiplayer.multiplayer_peer is ENetMultiplayerPeer:
            quit(1)
            return
        print("LAN ready")
    var dashed := false
    var revived := false
    var down := false
    var finished_round := 0
    var chosen := false
    var verified := false
    var crafted := false
    var requested := false
    var end := Time.get_ticks_msec()+40000
    while Time.get_ticks_msec()<end:
        await physics_frame
        if not duo.lan.active: continue
        if duo.lan.epoch==3 and duo.frame_id>8 and not scene.fight.state.is_empty():
            if crafted and scene.fight.state.perks.slots[0]==0 and verified and scene.fight.state.level==1 and scene.fight.state.perks.spent==0 and finished_round==2 and dashed and down and revived and scene.kills==0 and duo.local_hp==100 and duo.other_hp==100:
                print("PASS LAN restart")
                if host: await create_timer(0.4).timeout
                quit(0)
                return
            break
        if duo.lan.epoch>2 or duo.frame_id==0 or duo.lan.epoch==finished_round: continue
        var guest = duo.mate if host else scene.hero
        if not host and duo.lan.epoch==1 and duo.frame_id<5: guest.wants_dash = true
        if duo.lan.epoch==1 and duo.frame_id<35 and guest.position.z < -1: dashed = true
        if duo.lan.epoch==1:
            if duo.local_hp==0 or duo.other_hp==0: down=true
            elif down: revived=true
        if duo.lan.epoch==2 and not scene.fight.state.is_empty():
            var state: Dictionary = scene.fight.state
            if not requested and state.perks.slots[1]==1:
                requested = true
                var button := InputEventJoypadButton.new()
                button.button_index = JOY_BUTTON_Y if host else JOY_BUTTON_A
                button.pressed = true
                root.push_input(button)
            if not crafted and state.perks.slots[0]==(2 if host else 3) and state.other_perks.slots[0]==(3 if host else 2):
                crafted = true
                print("PASS independent weapon choices")
            if state.level>1 and not chosen:
                chosen = true
                var event := InputEventKey.new()
                event.physical_keycode = KEY_F if host else KEY_E
                event.pressed = true
                root.push_input(event)
            if state.perks.spent==1 and state.other_perks.spent==1 and state.level>=3:
                var mine: Dictionary = state.perks
                var other: Dictionary = state.other_perks
                if mine.dash==int(host) and other.dash==int(not host) and mine.vitality==int(not host) and other.vitality==int(host):
                    if not verified: print("PASS shared XP and personal upgrades")
                    verified = true
        if scene.fight.finished:
            print("RESULT ",scene.kills," ",duo.local_hp if host else duo.other_hp," ",duo.other_hp if host else duo.local_hp)
            if duo.lan.epoch==1 and (duo.local_hp!=0 or duo.other_hp!=0): break
            if duo.lan.epoch==2 and (scene.kills!=32 or not scene.fight.state.complete): break
            finished_round = duo.lan.epoch
            if host:
                await create_timer(0.3).timeout
                duo.lan.restart()
            continue
        if not host: continue
        if duo.lan.epoch==2:
            if duo.frame_id<25:
                scene.hero.position = Vector3(-1,0,-4)
                duo.mate.position = Vector3(1,0,-4)
            elif scene.fight.state.complete:
                scene.hero.position = scene.fight.EXIT+Vector3.LEFT
                duo.mate.position = scene.fight.EXIT+Vector3.RIGHT
            elif duo.frame_id%26==2:
                for body in [scene.hero,duo.mate]:
                    body.position = Vector3(0,10,0)
                    body.velocity = Vector3.ZERO
            elif duo.frame_id%26==4:
                scene.hero.wants_slam = true
            continue
        # Arrange contacts and exit positions on the host. Both peers use real network snapshots.
        if duo.frame_id==35:
            scene.hero.position = Vector3(0,0,15)
            duo.mate.position = Vector3(0,0,-12)
        if duo.frame_id>=36 and not down:
            for i in scene.fight.state.robots.size()/8:
                var data = scene.fight.state.robots
                if data[i*8+2]>0:
                    duo.mate.position = Vector3(data[i*8],0,data[i*8+1])
                    break
        if down and not revived:
            duo.mate.position = Vector3(17,0,17)
            scene.hero.position = Vector3(16,0,17)
        if revived:
            scene.hero.position = Vector3(-1,0,0)
            duo.mate.position = Vector3(1,0,0)
            if scene.fight.state.complete:
                scene.hero.position = scene.fight.EXIT+Vector3.LEFT
                duo.mate.position = scene.fight.EXIT+Vector3.RIGHT
    print("FAIL LAN ",duo.lan.status," ",duo.frame_id," dash ",dashed," down ",down," revived ",revived," kills ",scene.kills)
    quit(1)
