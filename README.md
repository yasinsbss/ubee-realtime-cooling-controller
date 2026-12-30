# uBee Real-Time Cooling Controller

EHB326E project 4 models a real-time cooling controller with a uBee RISC-V core, four periodic tasks, interrupt handling, watchdog supervision, PWM output, and binary telemetry over UART.

## Design

- `fw/control.s` schedules the safety, sensor, fan, and UART tasks. `fw/imem.hex` is the prebuilt instruction image.
- `rtl/cooling.sv` models the memory-mapped peripherals, temperature, PWM, and event timing.
- `sim/tb.sv` exercises seven scenarios including nominal operation, emergency interrupts, deadline misses, watchdog expiry, and overheating.

## Run in Vivado

Close the current Vivado project and source `run.tcl` in the Tcl console. Use the path to your checkout.

```tcl
source C:/uBee/HW4/run.tcl
```

The script generates a simulation project and writes fresh logs to `results/`. A successful run ends with `PASS HW4`. The run requires an installed Vivado device family and uses the included firmware image.

Verify the archived Vivado run against the independent Verilator logs with `python3 verify.py`. To verify fresh Vivado results, run `python3 verify.py results`.

## Recorded validation

All 50 expected interrupts were acknowledged within the 3 µs simulation bound. The worst recorded interrupt latency was 1,268 ns. In the nominal scenario all four periodic tasks met their deadlines:

| Task | Period (cycles) | Deadline (cycles) | Worst response (cycles) |
| --- | ---: | ---: | ---: |
| Safety | 400 | 180 | 49 |
| Sensor | 600 | 340 | 72 |
| Fan | 1,200 | 500 | 118 |
| UART | 2,400 | 800 | 760 |

The [timing record](evidence/results/timing.csv), [event trace](evidence/results/events.csv), [serial packets](evidence/results/uart.csv), and [status log](evidence/results/status.txt) capture the simulation results. The stressed scenarios demonstrate how the controller signals and handles faults in the model.

## Upstream

The processor RTL is from [GSTL-ITU/uBee](https://github.com/GSTL-ITU/uBee). The [core manifest](core.sha256) records the bundled RTL checksums.
