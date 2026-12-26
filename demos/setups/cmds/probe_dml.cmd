; probe_dml.cmd - DML quoting probe (DEMO-PLAN 9 step 4, decision D-3). NOT YET RUN.
; Loads probe.dml: one Marker per risky Design Note value. Then read each note back with the
; bridge and compare it with probe.dml:
;   d.call("eval", 'Property.Get(Object.Named("DS_Probe_1"), "DesignNote")')   ... up to DS_Probe_9
; A parse error stops dbmod_load at that line (dbmod.log): that value is DML-unsafe, and the
; markers after it were not tested - remove it and run again.
; The result decides which dml_safe=false objects (apply_unsafe.json) can move into the DMLs.
dbmod_load .\dsdemo\cmds\probe.dml
