; build_room.cmd - builds the demo room (demos/README.md section 1) and saves dsdemo.mis.
; UNTESTED. First run is a calibration run: watch each step, fix this file, run again.
; Run from DromEd edit mode with the files copied to <DromEd dir>\dsdemo\ :
;     run .\dsdemo\build_room.cmd
; Sources: toolkit Default.bnd / cmds\*.cmd (primary), Command Help.rtf (secondary).

; --- 1. empty world ----------------------------------------------------------------
; VERIFY: may ask to save the current mission first. Skip this line to build into an open, empty mission.
new_world

; --- 2. one cube brush, made air -----------------------------------------------------
; Command Help: "makes a new brush identical to the last brush selected but 2,2,2".
; VERIFY: what it does with no previous brush; if nothing appears, press Ctrl+Ins once by hand
; (toolkit bind "new_brush 1") and start this file at step 3.
new_brush
; toolkit bind j: air
set_medium 1

; --- 3. size 2x2x2 -> 32x32x12 ---------------------------------------------------------
; CALIBRATE: assumes one brush_stretch step adds 1 unit to the full size (0.5 per side,
; default scale_factor). After the first run read the size in the brush dialog and
; change the number of run lines. 3 x 10 steps = +30 on x and y, 1 x 10 = +10 on z.
run .\dsdemo\grow_e10.cmd
run .\dsdemo\grow_e10.cmd
run .\dsdemo\grow_e10.cmd
run .\dsdemo\grow_n10.cmd
run .\dsdemo\grow_n10.cmd
run .\dsdemo\grow_n10.cmd
run .\dsdemo\grow_up10.cmd

; --- 4. build ------------------------------------------------------------------------
; As the toolkit's Portalize.cmd, minus its KCTools lighting step.
compress_br_ids
clear_surface_cache
set no_auto_relight 1
set_lighting_mode 0
portalize
; editor display only (toolkit StartUp.cmd); in-game light still needs a light or ambient.
light_bright

; --- 5. save ---------------------------------------------------------------------------
; A filename argument saves without a dialog (toolkit DoOpti.cmd: save_mission Done.mis).
save_mission dsdemo.mis
