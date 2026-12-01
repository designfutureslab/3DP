; pulsar_init.g — initialise the globals the daemon and macros depend on.
;
; Called from config.g BEFORE the M92 line (config.g's M92 reads
; global.pulsar_steps_per_mm from here), and re-called by the start/stop
; and debug macros. Safe to re-run: every user-facing global is guarded
; with `if !exists`, so re-running never resets a value changed at runtime.
; pulsar_mm_per_rev is the exception — it's DERIVED, so it is recomputed
; on every call to stay consistent with the hardware constants.
;
; RATE IS IN SCREW RPM.
;   The robot / GH / DWC only ever talk in screw RPM (pulsar_rpm). The
;   daemon converts RPM to an E feedrate itself, every chunk:
;       F (mm/min) = pulsar_rpm x pulsar_mm_per_rev
;   where pulsar_mm_per_rev = E-mm the Duet must command for ONE turn of
;   the screw. That depends only on the physical drive train:
;       motor pulses/rev (set on the DYZE uSTEP switch: pos 2 = 3200)
;     x gearbox ratio     (Pulsar Atom = 6.23:1; big Pulsar = 11.46:1)
;     / steps per mm      (M92 E — config.g uses pulsar_steps_per_mm)
;   For the Atom: 3200 x 6.23 / 1000 = 19.936 mm of E per screw turn,
;   so 30 RPM ~= 598 mm/min (the old F600 default).
;   If you re-calibrate steps/mm, change pulsar_steps_per_mm (config.g's
;   M92 follows it) and RPM stays physically correct. For a different
;   Pulsar or a different uSTEP setting, change the two constants below.
;
; RESPONSIVENESS (see daemon.g): the daemon loops over SHORT chunks with
; no dwell, so the screw turns continuously. Live control = setting
; pulsar_rpm / pulsar_running directly over Telnet (immediate meta-
; commands, not queued motion). Working in RPM adds nothing to latency —
; it's one multiply per chunk on the Duet.
;
;   pulsar_rpm     : screw RPM. The live rate / "flow" knob. Must be > 0
;                    while running (pause via pulsar_running, not rpm 0).
;   pulsar_chunk   : mm of E per daemon move. Sets how much extrusion is
;                    committed ahead of a pause/rate change (queue depth x
;                    chunk). Small keeps that bounded — 2 mm default.
;
; Block terminators: dedent-based (RRF 3.6 rejects `end` and `endif`).

; --- drive-train constants (Pulsar Atom on DYZE driver, uSTEP = 2) ---
if !exists(global.pulsar_motor_pulses_per_rev)
  global pulsar_motor_pulses_per_rev = 3200
if !exists(global.pulsar_gear_ratio)
  global pulsar_gear_ratio = 6.23
if !exists(global.pulsar_steps_per_mm)
  global pulsar_steps_per_mm = 1000

; --- live control ---
if !exists(global.pulsar_running)
  global pulsar_running = false
if !exists(global.pulsar_rpm)
  global pulsar_rpm = 30
if !exists(global.pulsar_chunk)
  global pulsar_chunk = 2

; --- derived: E-mm per screw revolution (always recomputed) ---
if !exists(global.pulsar_mm_per_rev)
  global pulsar_mm_per_rev = 0
set global.pulsar_mm_per_rev = global.pulsar_motor_pulses_per_rev * global.pulsar_gear_ratio / global.pulsar_steps_per_mm
