; Debug button — report the Pulsar daemon state to the console.
;
; Temps are already live on the DWC dashboard; this shows the daemon
; globals you can't otherwise see at a glance.

M98 P"0:/sys/pulsar_init.g"
echo "PULSAR  running=" ^ global.pulsar_running ^ "  rpm=" ^ global.pulsar_rpm ^ "  (= " ^ (global.pulsar_rpm * global.pulsar_mm_per_rev) ^ " mm/min E)  chunk=" ^ global.pulsar_chunk ^ " mm"
echo "PULSAR  drive train: " ^ global.pulsar_motor_pulses_per_rev ^ " pulses/rev x " ^ global.pulsar_gear_ratio ^ " gear / " ^ global.pulsar_steps_per_mm ^ " steps/mm = " ^ global.pulsar_mm_per_rev ^ " mm per screw rev"
