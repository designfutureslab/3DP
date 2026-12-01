; pulsar_arm.g — get the extruder ready to print. Nothing extrudes.
;
; Usage:  M98 P"0:/macros/pulsar_arm.g"          ; keep the current feed
;         M98 P"0:/macros/pulsar_arm.g" F600     ; also set the feed
;
; Called once by the Pulsar_Setup command (pulsar_arm()), on the start
; pose, after the operator presses Continue. It's the clean-slate half
; of the old pulsar_start.g — the screw stays STOPPED. Pulsar_On
; (pulsar_unretract + pulsar_run) is what actually starts the screw.
;
; Clean slate, so a print can never inherit stale state from a previous
; run or from bench testing:
;   1. pulsar_running = false + M400  → daemon idle, queue empty
;   2. T0, M83, G92 E0, M221 100      → known extrusion state
; The feed is left as-is unless F is given — Pulsar_Rate_<F> sets it
; before the first Pulsar_On anyway.
;
; Block terminators: dedent-based (see daemon.g).

M98 P"0:/sys/pulsar_init.g"

; --- clean slate: stop the daemon and drain anything already queued ---
set global.pulsar_running = false
M400

; --- known extrusion state ---
T0                        ; Pulsar tool (extruder drive) current
M83                       ; relative extrusion
G92 E0                    ; zero the E origin
M221 S100                 ; clear any leftover extrusion factor

if exists(param.F)
  set global.pulsar_feed = param.F

echo "PULSAR armed (screw stopped, feed=" ^ global.pulsar_feed ^ " mm/min)"
