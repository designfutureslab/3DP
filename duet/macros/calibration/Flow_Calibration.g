; Flow_Calibration.g — 10-step gravimetric flow calibration.
;
; Extrudes for a fixed time (default 30 s) at 10 feeds spread evenly from
; Fmin to Fmax, and after each one asks you to weigh the extrudate. The
; result maps commanded F (mm/min) -> real deposition (g/min, mm3/s), so
; GH can pick F values for a target bead instead of trusting steps/mm.
;
; RUN FROM: DWC -> Macros -> calibration -> Flow_Calibration
; BEFORE RUNNING: zones at temp and soaked (preheat_purge or the preheat
; macro), hopper full, catch cup + scale (0.1 g or better) ready.
;
; Per step:
;   1. Prompt: zero the scale, hold the cup under the nozzle, press OK.
;      Press CANCEL instead to stop the run (e.g. the previous step
;      stalled or skipped) — rows already written are kept.
;   2. Extrudes F x seconds / 60 mm of E at F, then waits (M400).
;   3. Prompt: type the grams. A CSV row is appended IMMEDIATELY.
;
; Fmax: DYZE doesn't publish an Atom max feed we could confirm. On the
; old 24 V onboard driver PETG stalled ~F720; on the 48 V DYZE driver it
; should go well beyond. Start with Fmax 1200 and listen — if the screw
; skips/grinds, cancel at the next prompt; the last clean step is your
; practical ceiling. Raise Fmax on a later run if the top step was clean.
;
; Output: 0:/sys/pulsar-flowcal.csv  (OVERWRITTEN each run — download it
; first if you want to keep a previous run)
;   material,feed_mm_min,seconds,grams,g_per_min,mm3_per_s
;   g_per_min = grams x 60 / seconds
;   mm3_per_s = grams / seconds / density x 1000   (density in g/cm3)
;
; Download / import into Grasshopper:
;   http://172.22.22.100/rr_download?name=/sys/pulsar-flowcal.csv
;   (or DWC -> System -> pulsar-flowcal.csv -> Download)
;
; RRF notes: needs RRF 3.5+ for M291 input dialogs (this Duet runs 3.6).
; All vars are declared BEFORE the while loop — RRF won't re-declare a
; `var` inside a loop body. Block terminators are dedent-based.

; --- safety: refuse to push cold plastic (48 V driver has the torque to
; --- damage something). Both zones must be at least 180 C.
if heat.heaters[0].current < 180 || heat.heaters[1].current < 180
  abort "Flow cal: preheat first - both zones must be at least 180 C"

; --- inputs ---
M291 S7 R"Flow cal" P"Material name (e.g. PETG)" L1 H20 T0
var mat = input

M291 S6 R"Flow cal" P"Material density g/cm3 (PETG 1.27, PLA 1.24, ABS 1.04)" L0.5 H3 F1.27 T0
var dens = input

M291 S5 R"Flow cal" P"Fmin - slowest feed (mm/min)" L10 H6000 F100 T0
var fmin = input

M291 S5 R"Flow cal" P"Fmax - fastest feed (mm/min)" L20 H6000 F1200 T0
var fmax = input

M291 S5 R"Flow cal" P"Seconds per step" L5 H120 F30 T0
var secs = input

; --- loop state (declared up front; only `set` inside the loop) ---
var i = 0
var f = 0
var g = 0

; --- clean state: stop the daemon and drain anything queued ---
set global.pulsar_running = false
M400
T0
M83

echo >"0:/sys/pulsar-flowcal.csv" "material,feed_mm_min,seconds,grams,g_per_min,mm3_per_s"
echo "FLOW CAL " ^ var.mat ^ ": F" ^ var.fmin ^ " -> F" ^ var.fmax ^ ", " ^ var.secs ^ " s per step"

while var.i < 10
  set var.f = floor(var.fmin + var.i * (var.fmax - var.fmin) / 9 + 0.5)
  M291 S3 R"Flow cal" P{"Step " ^ (var.i + 1) ^ "/10: F" ^ var.f ^ " for " ^ var.secs ^ " s. Zero the scale, cup under the nozzle, then OK. (Cancel = stop the run.)"} T0
  echo "FLOW CAL step " ^ (var.i + 1) ^ "/10 extruding at F" ^ var.f
  G1 E{var.f * var.secs / 60} F{var.f}
  M400
  M291 S6 R"Flow cal" P{"Step " ^ (var.i + 1) ^ "/10 (F" ^ var.f ^ ") done. Weigh it - enter GRAMS"} L0 H1000 F0 T0
  set var.g = input
  echo >>"0:/sys/pulsar-flowcal.csv" var.mat ^ "," ^ var.f ^ "," ^ var.secs ^ "," ^ var.g ^ "," ^ (var.g * 60 / var.secs) ^ "," ^ (var.g / var.secs / var.dens * 1000)
  echo "FLOW CAL step " ^ (var.i + 1) ^ ": F" ^ var.f ^ " -> " ^ var.g ^ " g (" ^ (var.g * 60 / var.secs) ^ " g/min)"
  set var.i = var.i + 1

echo "FLOW CAL complete: 0:/sys/pulsar-flowcal.csv"
M291 S1 R"Flow cal" P"Done. Results in /sys/pulsar-flowcal.csv (DWC -> System, or rr_download). Heaters left ON." T10
