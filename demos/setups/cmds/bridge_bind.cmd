; bridge_bind.cmd - key bind that lets an agent trigger the MCP bridge in edit mode
; (docs/research/DEMO-MISSIONS.md 7.4). NOT YET RUN.
; The agent rewrites .\mcp.cmd (e.g. "script_test <bridge objid>") and sends F12 to DromEd.
; UNVERIFIED: whether "edit bind" works as a console command; if not, put the same line into
; user.bnd. Also unverified: whether "run" re-reads a changed mcp.cmd each time.
edit bind f12 "run .\mcp.cmd"
