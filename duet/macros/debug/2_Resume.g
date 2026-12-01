; Debug button — resume / start the screw at the current pulsar_rpm.
;
; Same as the robot's pulsar_resume(). If rpm is 0 for some reason,
; bump it to a sane default first so the daemon actually turns.

M98 P"0:/sys/pulsar_init.g"
if global.pulsar_rpm <= 0
  set global.pulsar_rpm = 30
set global.pulsar_running = true
echo "PULSAR resumed at " ^ global.pulsar_rpm ^ " RPM"
