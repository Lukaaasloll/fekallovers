"""Offline checks: LUAU_BIN=/path/to/luau python -m unittest discover -s tests -p test_einstein_pf.py -v."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "einstein_pf.lua").read_text(encoding="utf-8")
MOCKS = (ROOT / "tests/einstein_pf_mocks.luau").read_text(encoding="utf-8")
LUAU = os.environ.get("LUAU_BIN") or shutil.which("luau")


@unittest.skipUnless(LUAU, "Install the Luau CLI or set LUAU_BIN")
class EinsteinPFTests(unittest.TestCase):
    def run_luau(self, checks):
        with tempfile.TemporaryDirectory() as directory:
            script = Path(directory) / "check.luau"
            script.write_text(MOCKS + "\n" + SOURCE + "\ndo\n" + checks + "\nend\n", encoding="utf-8")
            result = subprocess.run([LUAU, str(script)], capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_initialization_and_unload(self):
        self.run_luau("""
            assert(root.Parent==gui and gui.Parent==CoreGui)
            assert(currentPage==pages.AIM and pages.AIM.page.Visible)
            assert(not cfg.movement_enabled and not cfg.vm_enabled and Mock.moves==0)
            assert(pages.AIM.btn.TextColor3==GS.bg_outer)
            getgenv().__einstein_pf_unload()
            assert(not runtime.active and gui.Parent==nil and next(Mock.bindings)==nil)
            for _,connection in ipairs(conns) do assert(not connection.Connected) end
            getgenv().__einstein_pf_unload()
        """)

    def test_named_and_color_team_folders(self):
        self.run_luau("""
            local ours=Mock.team("Phantoms","Bright blue")
            local theirs=Mock.team("Ghosts","Bright orange")
            LP.Team=ours
            local folder=Instance.new("Folder",Workspace); folder.Name="Players"
            local own=Instance.new("Folder",folder); own.Name="Phantoms"
            local other=Instance.new("Folder",folder); other.Name="Bright orange"
            local friend=Mock.character(own)
            local enemy=Mock.character(other)
            assert(isAlly(friend) and not isEnemy(friend))
            assert(isEnemy(enemy) and not isAlly(enemy))
            LP.Team=theirs
            assert(isEnemy(friend) and not isEnemy(enemy))
        """)

    def test_unknown_ambiguous_and_missing_teams(self):
        self.run_luau("""
            local ours=Mock.team("Phantoms","Bright blue"); LP.Team=ours
            local rootFolder=Instance.new("Folder",Workspace); rootFolder.Name="Players"
            local unknown=Instance.new("Folder",rootFolder); unknown.Name="Unknown"
            local model=Mock.character(unknown)
            assert(not isEnemy(model) and not isAlly(model))
            unknown.Name="Bright blue"
            Mock.team("Duplicate","Bright blue")
            assert(not isEnemy(model) and not isAlly(model))
            LP.Team=nil
            assert(not isEnemy(model))
            cfg.team_check=false
            assert(isEnemy(model))
            LP.Character=model
            assert(not isEnemy(model))
        """)

    def test_replication_owner_overrides_appearance(self):
        self.run_luau("""
            local ours=Mock.team("Phantoms","Bright blue"); LP.Team=ours
            local friend=Instance.new("Player",Players); friend.Team=ours
            local model,head,torso=Mock.character(Workspace)
            head.Name="random head"
            Mock.modules.ReplicationInterface={operateOnAllEntries=function(callback)
                callback(friend,{_alive=true,_thirdPersonObject={_characterModel=model,_characterModelHash={Head=head,Torso=torso}}})
            end}
            refreshPlayerMetadata()
            assert(isAlly(model) and not isEnemy(model) and getHead(model)==head)
        """)

    def test_highlight_filters_and_team_switch(self):
        self.run_luau("""
            local ours=Mock.team("Phantoms","Bright blue"); LP.Team=ours
            local enemyPlayer=Instance.new("Player",Players); enemyPlayer.Team=Mock.team("Ghosts","Bright orange")
            local model=Mock.character(Workspace); enemyPlayer.Character=model
            cfg.chams_enabled=true
            updateChams_one(model)
            assert(chams_cache[model] and chams_cache[model].Adornee==model)
            enemyPlayer.Team=ours
            updateChams_one(model)
            assert(chams_cache[model]==nil)
        """)

    def test_arrows_hide_missing_parts_and_are_pruned(self):
        self.run_luau("""
            local model=Mock.character(Workspace)
            local arrow=newDraw("Triangle",{Visible=true})
            arrow_cache[model]={tri=arrow}
            cfg.arrow_enabled=true; cfg.team_check=false
            model:FindFirstChild("Torso"):Destroy()
            updateArrow_one(model)
            assert(not arrow.Visible)
            arrow.Visible=true
            RS.Heartbeat:Fire()
            assert(arrow.removals==1 and arrow_cache[model]==nil)
            assert(table.find(drawings_all,arrow)==nil)
        """)

    def test_stationary_and_moving_intercepts(self):
        self.run_luau("""
            for _,velocity in ipairs({Vector3.zero,Vector3.new(25,0,0),Vector3.new(0,5,-20)}) do
                local origin=Vector3.new(5,3,7)
                local target=Vector3.new(0,10,-500)
                local gravity=Vector3.new(0,-196.2,0)
                local aim,launch,time,acceleration=solveIntercept(origin,target,velocity,1500,gravity,3)
                assert(aim and time>0)
                Mock.close(launch.Magnitude,1500)
                local impact=origin+launch*time+acceleration*(time*time/2)
                assert((impact-target-velocity*time).Magnitude<1e-5)
            end
        """)

    def test_accelerating_projectiles_and_unreachable_targets(self):
        self.run_luau("""
            for _,along in ipairs({-50,100}) do
                local target=Vector3.new(30,0,-500)
                local _,launch,time,acceleration=solveIntercept(Vector3.zero,target,Vector3.zero,500,Vector3.new(0,-50,0),3,along)
                assert(time and (launch*time+acceleration*(time*time/2)-target).Magnitude<1e-5)
            end
            assert(solveIntercept(Vector3.zero,Vector3.new(100,0,0),Vector3.new(200,0,0),100,Vector3.zero,3)==nil)
            assert(solveIntercept(Vector3.zero,Vector3.new(1000,0,0),Vector3.zero,10,Vector3.new(0,-196.2,0),3)==nil)
            assert(solveIntercept(Vector3.zero,Vector3.one,Vector3.zero,0,Vector3.zero,3)==nil)
        """)

    def test_equipped_weapon_stats_refresh(self):
        self.run_luau("""
            local speed=1500
            local weapon={_weaponName="Test",_weaponData={bulletaccel=10},getWeaponStat=function(_,stat)
                if stat=="bulletspeed" then return speed end
            end}
            Mock.modules.WeaponControllerInterface={getActiveWeaponController=function()
                return {getActiveWeapon=function() return weapon end}
            end}
            Mock.modules.PublicSettings={bulletAcceleration=Vector3.new(0,-150,0)}
            local stats=getPredictionStats()
            assert(stats.speed==1500 and stats.acceleration.Y==-150 and stats.along==10)
            speed=2300; Mock.now+=0.3
            assert(getPredictionStats().speed==2300)
            cfg.prediction_manual=true; cfg.prediction_speed=1200
            assert(getPredictionStats().speed==1200)
        """)

    def test_prediction_marker_and_path_toggle(self):
        self.run_luau("""
            LP.Team=Mock.team("Phantoms","Bright blue")
            local rootFolder=Instance.new("Folder",Workspace); rootFolder.Name="Players"
            local enemyFolder=Instance.new("Folder",rootFolder); enemyFolder.Name="Ghosts"
            Mock.team("Ghosts","Bright orange")
            local model,head=Mock.character(enemyFolder)
            cfg.prediction_enabled=true; cfg.prediction_manual=true
            updatePrediction()
            assert(prediction_drawings.marker.Visible and prediction_drawings.label.Visible)
            assert(#prediction_drawings.path==24 and prediction_drawings.path[24].Visible)
            cfg.prediction_trail=false; updatePrediction()
            for _,line in ipairs(prediction_drawings.path) do assert(not line.Visible) end
            cfg.prediction_enabled=false; updatePrediction()
            assert(not prediction_drawings.marker.Visible and prediction_status=="Off")
        """)

    def test_frame_updates_report_no_errors(self):
        self.run_luau("""
            RS.Heartbeat:Fire()
            RS.RenderStepped:Fire()
            for _,callback in pairs(Mock.bindings) do callback() end
            assert(next(runtime.errors)==nil)
        """)

    def test_aspect_stretch_restore_and_camera_replacement(self):
        self.run_luau("""
            cfg.aspect_enabled=true; cfg.aspect_stretch=true; cfg.aspect_ratio="4:3"
            updateAspect()
            Mock.close(Camera.ViewStretch,4/3)
            assert(not cfg.vm_enabled and Mock.moves==0 and Camera.FieldOfView==80)
            cfg.aspect_ratio="16:10"; updateAspect(); Mock.close(Camera.ViewStretch,10/9)
            local old=Camera
            local replacement=Instance.new("Camera",Workspace)
            replacement.ViewportSize=Vector2.new(1600,900); replacement.FieldOfView=75
            replacement.FieldOfViewMode=Enum.FieldOfViewMode.Vertical; replacement.ViewStretch=1
            Workspace.CurrentCamera=replacement; updateAspect()
            assert(old.ViewStretch==1)
            cfg.aspect_enabled=false; updateAspect()
            assert(replacement.ViewStretch==1 and replacement.FieldOfView==75)
        """)

    def test_letterbox_and_fov_changes(self):
        self.run_luau("""
            cfg.aspect_enabled=true; cfg.aspect_stretch=false
            cfg.aspect_lock_fov=true; cfg.aspect_fov=100
            updateAspect()
            assert(b_l.Visible and b_r.Visible and not b_t.Visible and Camera.FieldOfView==100)
            Mock.close(b_l.Size.X.Offset,240)
            Mock.aiming=true; Camera.FieldOfView=35; updateAspect(); assert(Camera.FieldOfView==35)
            cfg.aspect_enabled=false; updateAspect()
            assert(Camera.FieldOfView==80 and not b_l.Visible)
            local horizontal,vertical=aspectPadding(1080,1920,4/3)
            assert(horizontal==0 and vertical>0)
        """)

    def test_missing_stretch_property_falls_back(self):
        self.run_luau("""
            Camera.ViewStretch=nil
            cfg.aspect_enabled=true; cfg.aspect_stretch=true
            updateAspect()
            assert(b_l.Visible and aspect_status:find("unavailable",1,true))
        """)

    def test_movement_is_opt_in_and_restores_on_respawn(self):
        self.run_luau("""
            local character=Instance.new("Model",Workspace)
            local hum=Instance.new("Humanoid",character)
            hum.WalkSpeed=18; hum.JumpPower=42
            LP.Character=character
            RS.Heartbeat:Fire()
            assert(hum.WalkSpeed==18 and hum.JumpPower==42 and Mock.moves==0)
            cfg.movement_enabled=true; cfg.walkspeed=25; cfg.jumppower=60
            RS.Heartbeat:Fire()
            assert(hum.WalkSpeed==25 and hum.JumpPower==60 and Mock.moves==0)
            LP.CharacterRemoving:Fire()
            assert(hum.WalkSpeed==18 and hum.JumpPower==42)
        """)

    def test_viewmodel_cannot_move_player_and_offsets_do_not_accumulate(self):
        self.run_luau("""
            local character=Mock.character(Camera); LP.Character=character
            cfg.vm_enabled=true; cfg.vm_x=2
            vm_tick(); assert(Mock.moves==0)
            character.Parent=Workspace
            local vm=Mock.character(Camera)
            vm_tick(); Mock.close(vm:GetPivot().Position.X,2)
            vm_tick(); Mock.close(vm:GetPivot().Position.X,2)
            cfg.vm_enabled=false; vm_tick(); Mock.close(vm:GetPivot().Position.X,0)
            cfg.vm_enabled=true
            vm:FindFirstChild("Head").connected={character:FindFirstChild("Head")}
            local moves=Mock.moves; vm_tick(); assert(Mock.moves==moves)
        """)

    def test_tabs_search_and_control_refresh(self):
        self.run_luau("""
            pages.ESP.btn.MouseButton1Click:Fire()
            assert(currentPage==pages.ESP and not pages.AIM.page.Visible and pageTitle.Text=="Visuals")
            local toggle=pages.ESP.page:FindFirstChild("esp_enabled",true)
            toggle.MouseButton1Click:Fire(); assert(cfg.esp_enabled)
            search.Text="distance"
            assert(not toggle.Visible and pages.ESP.page:FindFirstChild("esp_max_dist",true).Visible)
            search.Text=""
            assert(toggle.Visible)
            cfg.vm_x=-1.3; refreshControls()
            assert(pages.VISUAL.page:FindFirstChild("vm_x",true):FindFirstChildOfClass("TextLabel").Text=="offset x")
            close.Activated:Fire(); assert(not root.Visible)
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},false); assert(root.Visible)
        """)

    def test_processed_hotkey_still_closes_and_reopens_menu(self):
        self.run_luau("""
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},true)
            assert(not root.Visible and not gui.Enabled)
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},true)
            assert(root.Visible and gui.Enabled)
        """)

    def test_escape_closes_menu_and_releases_search_focus(self):
        self.run_luau("""
            Mock.focusedTextBox=search
            UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape},true)
            assert(not root.Visible and not gui.Enabled and Mock.focusedTextBox==nil)
            UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.Escape},false)
            assert(not root.Visible)
        """)

    def test_hotkey_does_not_open_menu_while_typing_elsewhere(self):
        self.run_luau("""
            close.Activated:Fire()
            local chat=Instance.new("TextBox",LP:FindFirstChild("PlayerGui"))
            Mock.focusedTextBox=chat
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},true)
            assert(not root.Visible and Mock.focusedTextBox==chat)
            Mock.focusedTextBox=nil
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},true)
            assert(root.Visible)
        """)

    def test_menu_cursor_unlocks_each_frame_and_restores_on_close(self):
        self.run_luau("""
            assert(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled)
            UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
            UIS.MouseIconEnabled=false
            for _,callback in pairs(Mock.bindings) do callback() end
            assert(UIS.MouseBehavior==Enum.MouseBehavior.Default and UIS.MouseIconEnabled)
            assert(close.Modal and close.Active and close.Size.X.Offset>=40)
            close.Activated:Fire()
            assert(UIS.MouseBehavior==Enum.MouseBehavior.LockCenter and not UIS.MouseIconEnabled)
            UIS.MouseBehavior=Enum.MouseBehavior.LockCurrentPosition; UIS.MouseIconEnabled=true
            UIS.InputBegan:Fire({KeyCode=cfg.ui_key},true)
            close.Activated:Fire()
            assert(UIS.MouseBehavior==Enum.MouseBehavior.LockCurrentPosition and UIS.MouseIconEnabled)
        """)

    def test_unload_restores_cursor_while_menu_open(self):
        self.run_luau("""
            assert(UIS.MouseBehavior==Enum.MouseBehavior.Default)
            getgenv().__einstein_pf_unload()
            assert(UIS.MouseBehavior==Enum.MouseBehavior.LockCenter and not UIS.MouseIconEnabled)
            assert(next(Mock.bindings)==nil)
        """)

    def test_slider_drag_ends_outside_control(self):
        self.run_luau("""
            local slider=pages.AIM.page:FindFirstChild("aim_fov",true)
            local input=slider:FindFirstChild("SliderInput")
            local press={UserInputType=Enum.UserInputType.MouseButton1,Position=Vector2.new(100,0)}
            input.InputBegan:Fire(press)
            Mock.close(cfg.aim_fov,210)
            UIS.InputEnded:Fire(press)
            UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=Vector2.new(200,0)})
            Mock.close(cfg.aim_fov,210)
        """)

    def test_config_round_trip_and_invalid_values(self):
        self.run_luau("""
            cfg.esp_enabled=true; cfg.movement_enabled=true
            local saved=serializeConfig()
            HTTP:JSONEncode(saved)
            cfg.esp_enabled=false; cfg.chams_vis_col=Color3.new(0,0,0)
            applySavedConfig(saved)
            assert(cfg.esp_enabled and not cfg.movement_enabled)
            Mock.close(cfg.chams_vis_col.G,1)
            applySavedConfig({aim_fov=0/0,ui_key={kind="KeyCode",name="NotARealKey"},esp_enabled="bad",unknown=true})
            assert(cfg.aim_fov==100 and cfg.ui_key==Enum.KeyCode.RightShift and cfg.unknown==nil and cfg.esp_enabled)
        """)

    def test_save_and_load_buttons_refresh_switches(self):
        self.run_luau("""
            cfg.esp_enabled=true
            pages.CFG.page:FindFirstChild("save config",true).MouseButton1Click:Fire()
            assert(statusLabel.Text=="Config saved")
            cfg.esp_enabled=false
            pages.CFG.page:FindFirstChild("load config",true).MouseButton1Click:Fire()
            assert(statusLabel.Text=="Config loaded" and cfg.esp_enabled)
        """)


if __name__ == "__main__":
    unittest.main()
