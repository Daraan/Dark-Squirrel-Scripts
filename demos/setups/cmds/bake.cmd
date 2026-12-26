; bake.cmd - load all station DMLs, then save the result as a separate mission. NOT YET RUN.
; Start from the template mission (Startpack copy or our dsdemo.mis) open in edit mode.
; Baking via dbmod_load + save is inferred (DEMO-MISSIONS 3), not confirmed. Never ship a baked
; .mis together with the same DMLs: the objects would exist twice.
run .\dsdemo\cmds\load_all.cmd
; VERIFY: save_mission may ask Yes/No if sim time has run (after game mode).
save_mission miss20_baked.mis
