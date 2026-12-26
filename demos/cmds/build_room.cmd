; build_room.cmd - step 1 of 2: geometry only, no build, no save. Safe to rerun while calibrating.
; Then run finish_room.cmd to portalize, light and save.
; UNTESTED. Run from DromEd edit mode with the files copied to <DromEd dir>\dsdemo\ :
;     run .\dsdemo\build_room.cmd
; Sources: toolkit Default.bnd, stock DEFAULT.BND, cmds\*.cmd (primary), Command Help.rtf (secondary).

; --- empty world with the defaults -----------------------------------------------------
; VERIFY: may ask to save the current mission first.
new_world

; --- one cube brush at the origin, made air --------------------------------------------
; Camera to the origin (Command Help: vm_teleport 50,25,-300), then the brush to the camera.
vm_teleport 0,0,0
; toolkit bind ctrl+ins: "make a cube"
new_brush 1
; NewDark: 2 = keep the fractional position (no grid snap). VERIFY the brush centre is 0,0,0.
brush_to_cam 2
; toolkit bind j: "make brush air"
set_medium 1

; --- size 2x2x2 -> 32x32x12 -------------------------------------------------------------
; CALIBRATE: the size of one stretch step is unknown. This assumes +1 unit of full size per
; step. Read the size in the brush dialog after this file, then change the number of lines
; (or type the size into the dialog once).
run .\dsdemo\grow_x10.cmd
run .\dsdemo\grow_x10.cmd
run .\dsdemo\grow_x10.cmd
run .\dsdemo\grow_y10.cmd
run .\dsdemo\grow_y10.cmd
run .\dsdemo\grow_y10.cmd
run .\dsdemo\grow_z10.cmd
