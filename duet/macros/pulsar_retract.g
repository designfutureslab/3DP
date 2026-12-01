; pulsar_retract.g — retract the extruder by a fixed amount.
;
; Usage:  M98 P"pulsar_retract.g" S<mm> F<mm_per_min>
; e.g.    M98 P"pulsar_retract.g" S3 F600
;
; Used by Pulsar_Off: pulsar_pause() then pulsar_retract(). The retract
; queues behind any daemon chunks still draining, so it runs right after
; the screw stops.
;
; Block terminators: dedent-based.

var mm   = 3.0
var feed = 600
if exists(param.S)
  set var.mm = param.S
if exists(param.F)
  set var.feed = param.F

M83                       ; relative extrusion — don't rely on the caller's mode
G1 E-{var.mm} F{var.feed}
