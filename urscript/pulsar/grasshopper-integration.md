# Pulsar control via Grasshopper Custom Commands

How to weave Pulsar extrusion control into a Grasshopper-generated UR
program using **Custom Command** components.

> **Command set (current).** Five commands, the same names as the other
> project: `Pulsar_Setup`, `Pulsar_On`, `Pulsar_Rate_<F>`, `Pulsar_Off`,
> `Pulsar_End`. Rate is an **F value (mm/min)** — the E feedrate the
> Duet's daemon runs the screw at. Preheat + purge are NOT in the print
> program: run the preheat routine (`preheat_purge.script` or the
> generated `<print>_preheat.urp`) first. Older components (Start, Stop,
> Pause, Pre/Post-Travel, Flow) are retired — delete them from the GH
> definition.

The GH component has four inputs we care about:

| Input | What it does |
|---|---|
| **Name** | Identifier on the GH canvas. Must be unique per distinct command code. |
| **Manufacturer** | `UR`. |
| **Command code** | URScript injected **inline** at the position of this component in the program flow. |
| **Declaration** | URScript injected **at the top of `Program()`**, alongside `pulsarTcp`, `pulsarWeight`, etc. — function definitions live here. |

### Indentation rule (important)

The GH plugin auto-indents only the **first line** of each Declaration
and Command code field to match the surrounding `Program()` context (2
spaces). Every subsequent line is passed through verbatim. So you must
manually prepend 2 spaces to every line after the first; function
bodies inside a `def ... end` block need 4 spaces. The first line is
the exception — leave it with no leading spaces, GH will indent it.

All the code blocks below are already pre-indented to this rule.
Paste them in as-is.

---

## The five commands

| Name | Where in GH | Command code | Notes |
|---|---|---|---|
| `Pulsar_Setup` | Start, on the start pose | `duet_open(...)`, handshake + popup on failure, `pulsar_clear_heater_faults()`, the operator's "press Continue" popup, then `pulsar_arm()` | The **only** command with a Declaration: it holds every `def`, once. Nothing extrudes yet. |
| `Pulsar_On` | On (start of each bead) | `pulsar_unretract([LD], [LE])`, then `pulsar_run()` | Same code every time, so one command. At the first bead the unretract is a small prime. |
| `Pulsar_Rate_<F>` | Extrusion rates | `pulsar_set_rate(<F>)` | One command per F value. **Round F to a whole number first.** The value is in the name, so commands with different code have different names (e.g. `Pulsar_Rate_600`). |
| `Pulsar_Off` | Off (end of each bead, before the travel move) | `pulsar_pause()`, then `pulsar_retract([LD], [LE])` | Stops the screw, then draws back before the move. |
| `Pulsar_End` | End, on the end pose | `pulsar_stop()`, `pulsar_cooldown()`, the "job done" popup, `duet_close()` | |

Tokens:

| Token | Meaning | Start with |
|---|---|---|
| `[LD]` | Retract / unretract distance (mm of E) | 3 |
| `[LE]` | Retract / unretract feed (mm/min) | 600 |
| `<F>` | Extrusion rate, E feed in mm/min, **rounded to an integer** | 600 (PETG) |

### Program shape

```
Pulsar_Setup        start pose: connect, clear faults, "Continue" popup, arm
Pulsar_Rate_600     set the rate before the first bead
Pulsar_On           unretract (first time = prime), screw on
  ...bead moves...
Pulsar_Rate_450     change rate mid-bead if needed
  ...bead moves...
Pulsar_Off          screw off, retract
  travel move
Pulsar_On
  ...bead moves...
Pulsar_Off
Pulsar_End          end pose: stop, cooldown, "job done" popup, close socket
```

**Vase mode** is just `Pulsar_Setup → Pulsar_Rate_<F> → Pulsar_On →`
the spiral `→ Pulsar_Off → Pulsar_End`.

If no `Pulsar_Rate_<F>` comes before the first `Pulsar_On`, the screw
runs at the Duet's current feed (600 after a reboot, or whatever the
last print left it at) — so always emit a Rate first.

### Timing — what blocks and what doesn't

- Only the popups block the robot. Everything else is fire-and-forget
  over Telnet; the UR never waits on the Duet during the print.
- Rate, On and Off take effect within about one daemon chunk (2 mm of E,
  a fraction of a second at normal feeds).
- `Pulsar_Off`'s retract queues behind the chunks still draining, so it
  happens right after the screw stops. The robot doesn't wait for it,
  so on a short travel the retract overlaps the start of the move.

---

## Pulsar_Setup

**Name**: `Pulsar_Setup` · **Manufacturer**: `UR`

**Declaration** *(paste as-is — every helper, once)*:

Note the `duet_send_m98` helper: it builds the `M98 P"filename" …`
line byte-by-byte using `socket_send_byte(34)` for each `"`, because
Polyscope 5.11 does NOT honour `\"` inside URScript string literals.

```
# Pulsar helpers — one copy, used by every Pulsar_* command.
  def duet_open(ip, port):
    socket_open(ip, port, "duet")
    sleep(0.2)
  end

  def duet_close():
    socket_close("duet")
  end

  def duet_send_line(line):
    socket_send_line(line, "duet")
  end

  def duet_send_m98(filename, params):
    socket_send_string("M98 P", "duet")
    socket_send_byte(34, "duet")
    socket_send_string("0:/macros/", "duet")
    socket_send_string(filename, "duet")
    socket_send_byte(34, "duet")
    socket_send_string(params, "duet")
    socket_send_byte(10, "duet")
  end

  def duet_send_line_and_read(line, timeout):
    socket_send_line(line, "duet")
    sleep(0.05)
    resp = socket_read_string("duet", "", "", False, timeout)
    return resp
  end

  def duet_handshake(timeout):
    resp = duet_send_line_and_read("M115", timeout)
    if (resp != ""):
      return True
    end
    return False
  end

  def pulsar_clear_heater_faults():
    duet_send_m98("pulsar_clear_faults.g", "")
    sleep(0.1)
  end

  def pulsar_show_temp():
    resp = duet_send_line_and_read("M105", 2.0)
    popup("Temp:" + resp, title="Pulsar", warning=False, error=False, blocking=True)
  end

  def pulsar_arm():
    duet_send_m98("pulsar_arm.g", "")
  end

  def pulsar_run():
    duet_send_line("set global.pulsar_running = true")
  end

  def pulsar_set_rate(feed):
    duet_send_line("set global.pulsar_feed = " + to_str(feed))
  end

  def pulsar_pause():
    duet_send_line("set global.pulsar_running = false")
  end

  def pulsar_retract(mm, feed):
    duet_send_m98("pulsar_retract.g", " S" + to_str(mm) + " F" + to_str(feed))
  end

  def pulsar_unretract(mm, feed):
    duet_send_m98("pulsar_unretract.g", " S" + to_str(mm) + " F" + to_str(feed))
  end

  def pulsar_stop():
    duet_send_m98("pulsar_stop.g", "")
  end

  def pulsar_cooldown():
    duet_send_m98("pulsar_cooldown.g", "")
  end
```

**Command code**:

```
duet_open("172.22.22.100", 23)
  if (duet_handshake(2.0) == False):
    popup("ERROR: the Duet did not respond. Check it is on and the network cable is in. Stopping.", title="Pulsar", warning=False, error=True, blocking=True)
    halt
  end
  pulsar_clear_heater_faults()
  popup("Pulsar connected. Check both zones are at temperature, then press Continue to start the print.", title="Pulsar", warning=False, error=False, blocking=True)
  pulsar_arm()
```

`pulsar_arm()` runs `pulsar_arm.g` on the Duet: it stops the daemon,
drains the queue and resets the extrusion state, with the screw left
**stopped**. To show the live temperatures in the Continue step, add
`pulsar_show_temp()` before the Continue popup.

---

## Pulsar_On

**Name**: `Pulsar_On` · **Manufacturer**: `UR` · **Declaration**: *(empty)*

```
pulsar_unretract([LD], [LE])
  pulsar_run()
```

---

## Pulsar_Rate_&lt;F&gt;

**Name**: `Pulsar_Rate_<F>` (e.g. `Pulsar_Rate_600`) · **Manufacturer**: `UR` · **Declaration**: *(empty)*

```
pulsar_set_rate(<F>)
```

Round F to an integer in GH, then build both the name and the code from
that same rounded value. Each distinct F is its own command.

---

## Pulsar_Off

**Name**: `Pulsar_Off` · **Manufacturer**: `UR` · **Declaration**: *(empty)*

```
pulsar_pause()
  pulsar_retract([LD], [LE])
```

---

## Pulsar_End

**Name**: `Pulsar_End` · **Manufacturer**: `UR` · **Declaration**: *(empty)*

```
pulsar_stop()
  pulsar_cooldown()
  popup("Job done. The heaters are cooling down.", title="Pulsar", warning=False, error=False, blocking=True)
  duet_close()
```

`pulsar_stop()` stops the daemon, drains the queue and releases the
motor; `pulsar_cooldown()` turns both heater zones off.

---

## Note on the Duet→UR ready DIO

Earlier revisions of this doc used a `debug_pulsar_ready` /
`pulsar_ready_pin` pair to gate on a Duet→UR hardware signal for
"heaters at temp". That's no longer needed for temperature — the
operator runs `preheat_purge.script` first, and `pulsar_preheat()`
there blocks on the socket reply itself until both zones are at temp,
so the heaters are already ready before the live program ever runs.

The `wait_for_pulsar_enabled(debug, pin)` function is kept in
`lib_pulsar.script` (not in the GH Declaration) purely as a placeholder for a *different* future use: a
Duet→UR safety signal (e-stop / pause) that would need its own wiring
and its own Duet-side macro logic, separate from
`pulsar_signal_ready.g` / `pulsar_signal_clear.g`. Don't wire those
existing signal macros up expecting them to gate temperature — that
job is already done.

## Standalone preheat `.urp`, auto-generated per print

For student use: alongside the main print file, have GH also write a
**second, self-contained `.urp`** that does nothing but connect, clear
faults, and blocking-preheat to the material's temps — named
`<printfilename>_preheat.urp` in the same folder as the print file.
Students run that once, wait for "Ready", then run the print file
(which no longer preheats itself). On back-to-back prints with the
heaters already hot, they just skip it.

Templates: `urscript/pulsar/templates/preheat_only.script` (the
URScript body alone) and `preheat_only.urp` (the same body wrapped in
the `.urp` XML container). Both use `[Barrell]` / `[Nozzle]` placeholders
— same find/replace convention as the rest of this doc — plus
`[PrintFileName]` for the `name=` attribute and the `<file>` reference.

### Assembling it in Grasshopper

1. Take the full text of `preheat_only.urp`.
2. Find/replace `[PrintFileName]` → the print's filename (no
   extension), `[Barrell]` → barrel temp, `[Nozzle]` → nozzle temp.
3. Write the result to `<same folder as the print file>/<printfilename>_preheat.urp`.
4. **Also** write the *inner script only* (`preheat_only.script`, same
   find/replace) to `<same folder>/<printfilename>_preheat.script` —
   same basename as the `<file>` tag inside the `.urp`, sitting next to
   it. This mirrors how Polyscope itself persists a saved program
   (`.urp` wrapper + `.script` body as siblings) and is the most likely
   fix for the failure mode below. Cheap to do even if it turns out not
   to be load-bearing.
5. Gate steps 3–4 behind your export toggle so students doing
   back-to-back prints can skip regenerating it.

### Known risk — a hand-built `.urp` failed once before

A `.urp` built with this exact XML skeleton was hand-authored earlier
in this project (no accompanying `.script` sibling) and failed to load
on the pendant — Polyscope reported only "could not be loaded," no
further diagnostic. The skeleton itself is proven (it matches real
`.urp` exports from this same GH pipeline that DO load and run), so the
leading theory is the missing sibling file, which step 4 above adds.
**Test this once on the pendant before rolling it out** — if it still
won't load, tell me the exact symptom (loads-but-errors vs.
won't-open-at-all) and we'll adjust from real data instead of guessing
again.

Also note: this is the first time `pulsar_preheat.g` will be triggered
from a *loaded, saved* UR program rather than the DWC console or a
pasted pendant script. The macro itself is proven (you've called it
directly via `M98 P"..."` from DWC), but run this supervised the first
time.

### Formatting rule for future edits

`<cachedContents>` is raw XML text, not CDATA. If the script body ever
needs a literal `<`, `>`, or `&` (e.g. a numeric comparison like
`f < pulsar_min_feed`), those characters **must** be XML-entity-escaped
(`&lt;`, `&gt;`, `&amp;`) in both the `.urp` and anywhere else the text
gets embedded — an unescaped one breaks the XML and likely produces the
same silent "could not be loaded" failure. The current
`preheat_only.script` contains none of these characters, so it's safe
as-is; check again before adding any comparison operators.
