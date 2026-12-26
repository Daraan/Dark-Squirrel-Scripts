; load_all.cmd - load every demo station DML into the open mission (DromEd, edit mode).
; NOT YET RUN. Syntax per docs/research/DEMO-MISSIONS.md 7.2 (";" starts a comment).
; Copy demos/setups/dml/*.dml to <DromEd dir>\dsdemo\dml\ first, then:  run .\dsdemo\cmds\load_all.cmd
; UNVERIFIED: the argument form of dbmod_load (path relative to the DromEd dir? quotes needed?).
; If dbmod_load stops at a parse error, dbmod.log ("dbmod_log 1" in cam.cfg) names the line.
;
; Gamesys first: 08-operators creates DS_Target instances. In the editor this bakes the
; archetypes into the session; for the shipped FM, dark.gam.dml goes next to the mission instead.
dbmod_load .\dsdemo\dml\dark.gam.dml
; 00-base first: the handler must exist before every other DScript object (DEMO-PLAN D-8).
dbmod_load .\dsdemo\dml\00-base.dml
dbmod_load .\dsdemo\dml\01-relay.dml
dbmod_load .\dsdemo\dml\02-count.dml
dbmod_load .\dsdemo\dml\03-timing.dml
dbmod_load .\dsdemo\dml\04-cond.dml
dbmod_load .\dsdemo\dml\05-qvar.dml
dbmod_load .\dsdemo\dml\06-copies.dml
dbmod_load .\dsdemo\dml\07-pingback.dml
dbmod_load .\dsdemo\dml\08-operators.dml
dbmod_load .\dsdemo\dml\09-expr.dml
dbmod_load .\dsdemo\dml\10-dhub.dml
dbmod_load .\dsdemo\dml\11-trigger.dml
; Design Notes a DML cannot carry: python tools/demo_apply.py demos/setups/dml/apply_unsafe.json --run --root <DromEd dir>
