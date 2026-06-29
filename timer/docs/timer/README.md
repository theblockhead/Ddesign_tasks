# timer (down_counter_timer)

Parametrised down-counter timer with a level-based `start` / `done` handshake.
RTL: [../../verilog/rtl/timer.sv](../../verilog/rtl/timer.sv)
TB : [../../verilog/tb/tb_timer.sv](../../verilog/tb/tb_timer.sv)
Timing diagrams: [Models/timer_timing.drawio](Models/timer_timing.drawio)

## Ports

| Port      | Dir | Width      | Description |
|-----------|-----|------------|-------------|
| `clk`     | in  | 1          | Reference clock |
| `rst_n`   | in  | 1          | Async active-low reset |
| `load`    | in  | 1          | Level. Capture `load_val` into the internal `load_val_q` register |
| `load_val`| in  | `WIDTH`    | Initial down-count value |
| `start`   | in  | 1          | Level. Hold high until `done` rises; deassert to acknowledge / re-arm |
| `done`    | out | 1          | Level. Asserts when `count` reaches 0; clears on `!start` or `load` |

`WIDTH` (parameter, default `8`) sets the counter bit-width.

## Protocol

- **load**  : update the stored initial value. Safe to assert any time. New value takes effect on the next `start`-driven countdown (does not disturb an in-flight count, but does clear `done` if it was high).
- **start** : level signal, held high until `done` rises. Drop `start` to acknowledge `done` and re-arm the counter from `load_val_q`.
- **done**  : level signal. Asserts when the count reaches zero. Clears when `start` is deasserted or `load` is asserted.
- Dropping `start` mid-count aborts. The next `start` runs the full interval from the latched `load_val_q`.

## Latency / Frequency vs Count

Let `f_clk` be the reference clock frequency and `T_clk = 1 / f_clk` its period.

For a programmed value `N = load_val`, the time from `start` rising to `done` rising is:

    t_done = (N + 1) * T_clk = (N + 1) / f_clk

i.e. `load_val = N` produces **N + 1** clock cycles of delay (`N = 0` is valid and yields a 1-cycle delay).

To program a desired delay `t_desired`:

    N = round(t_desired * f_clk) - 1
      = round(t_desired / T_clk) - 1

### Max delay (range)

    N_max   = 2^WIDTH - 1
    t_max   = 2^WIDTH * T_clk = 2^WIDTH / f_clk

### Worked examples

| f_clk   | T_clk  | Desired delay | N (load_val) | Actual delay         |
|---------|--------|---------------|--------------|----------------------|
| 100 MHz | 10 ns  | 100 ns        | 9            | 10 * 10 ns = 100 ns  |
| 100 MHz | 10 ns  | 1 µs          | 99           | 100 * 10 ns = 1 µs   |
| 50 MHz  | 20 ns  | 1 µs          | 49           | 50 * 20 ns = 1 µs    |
| 25 MHz  | 40 ns  | 10 µs         | 249          | 250 * 40 ns = 10 µs  |

### Range examples (max delay for given WIDTH @ 100 MHz)

| WIDTH | N_max | t_max     |
|-------|-------|-----------|
| 4     | 15    | 160 ns    |
| 8     | 255   | 2.56 µs   |
| 16    | 65535 | 655.36 µs |
| 24    | ~16M  | ~167.77 ms|

If `t_desired > t_max`, pick a larger `WIDTH` or cascade timers.

## Corner cases verified

See [tb_timer.sv](../../verilog/tb/tb_timer.sv) — 20 self-checks, all PASS on iverilog and Xcelium:

- async reset clears `count`, `done`
- basic countdown latency `N+1` (N = 3, 0, 2, 5, 7, 255)
- `done` held while `start` stays high (level, not pulse)
- `done` cleared by `!start` (re-arm)
- `done` cleared by `load` mid-run
- mid-count abort (`!start` before `done`) → next run uses full latched value
- new `load_val` takes effect only on the **next** `start`, not mid-run
- async reset mid-run clears state and resets `load_val_q` to 0

## Running

From `timer/`:

```sh
# Cadence Xcelium (SHM dumps auto-emitted via `ifdef XCELIUM)
xrun -sv -f verilog/filelist/tb_timer.f

# Icarus Verilog (VCD only)
iverilog -g2012 -o verilog/sim/tb_timer.vvp verilog/rtl/timer.sv verilog/tb/tb_timer.sv
( cd verilog/sim && vvp tb_timer.vvp )
```

Dumps land in `verilog/sim/` (`tb_timer.vcd`, plus `tb_timer.shm/` on Xcelium).
