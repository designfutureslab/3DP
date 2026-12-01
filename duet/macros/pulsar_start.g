; pulsar_start.g — begin continuous extrusion via the daemon.
;
; Usage:  M98 P"0:/macros/pulsar_start.g" S<screw_rpm>
; e.g.    M98 P"0:/macros/pulsar_start.g" S30
;
; S = screw RPM (same convention as a spindle's M3 S<rpm>). The daemon
; converts RPM to an E feedrate itself — see pulsar_init.g.
; Legacy: F<feed_mm_per_min> is still accepted and converted to RPM, so
; older programs keep working. If both are given, S wins.
;
; After this returns, global.pulsar_running is true and the daemon is
; feeding short chunks — the screw runs continuously. To change the rate
; live, set global.pulsar_rpm (the robot does this directly over Telnet,
; no macro needed). To pause, clear global.pulsar_running. Stop with
; pulsar_stop.g.
;
; CLEAN-SLATE START — we deliberately stop and drain FIRST, so a print
; can never inherit stale state from a previous run or from bench
; testing (e.g. a leftover pulsar_running=true, a half-drained queue, or
; an M221 factor someone set by hand). The sequence is:
;   1. pulsar_running = false + M400  → daemon idle, queue empty
;   2. reset E origin + M221 100      → known extrusion state
;   3. set rpm, then pulsar_running = true → screw starts
; This is why the print program doesn't need to "reset vars" itself —
; starting IS the reset.
;
; Block terminators: dedent-based (see daemon.g).

M98 P"0:/sys/pulsar_init.g"

var rpm = 30
if exists(param.F)
  set var.rpm = param.F / global.pulsar_mm_per_rev
if exists(param.S)
  set var.rpm = param.S

; --- clean slate: stop daemon and drain any leftover queued extrusion ---
set global.pulsar_running = false
M400

; --- known extrusion state ---
T0                        ; ensure Pulsar tool is current
M83                       ; relative extrusion
G92 E0                    ; zero the E origin for clean per-chunk moves
M221 S100                 ; clear any leftover extrusion factor

; --- go ---
set global.pulsar_rpm = var.rpm
set global.pulsar_running = true
echo "pulsar_start: " ^ var.rpm ^ " RPM (" ^ (var.rpm * global.pulsar_mm_per_rev) ^ " mm/min E)"
