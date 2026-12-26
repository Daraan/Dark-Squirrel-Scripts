; finish_room.cmd - step 2 of 2: room brush, build, light, save dsdemo.mis.
; Run after build_room.cmd, with the air brush still selected, and after placing the player start.
; UNTESTED. Run: run .\dsdemo\finish_room.cmd

; Room brush around the air brush, 5% bigger (stock DEFAULT.BND bind shift+ins "brush_to_room 5").
brush_to_room 5

; Build, as the toolkit's DoOpti.cmd minus its KCTools lighting step.
compress_br_ids
clear_surface_cache
set_lighting_mode 0
portalize

; In-game light without a light object (Command Help: ambient sets the mission ambient, "ambient 20").
ambient 20
; stock DEFAULT.BND bind ctrl+r: "relight_level 0"
relight_level 0
; editor display only (toolkit StartUp.cmd)
light_bright

rooms_build
ai_build_path_database
build_ai_room_database

; A filename argument saves without a dialog (toolkit DoOpti.cmd: save_mission Done.mis).
save_mission dsdemo.mis
