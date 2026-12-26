# Assignment 3: A RISC-V Processor in Chisel — NQ6154015

Repo: https://github.com/Suzu1Dev/ca2026-mycpu (pinned code commit 1eaedd7, initially 2bf6254)
Student ID: NQ6154015. Every number in this note comes from my own runs on this checkout; the commands are given so they can be repeated.

## Setup and workflow

- Fork clone with hooks, upstream remote, and STUDENT_ID = NQ6154015 committed.
- make fetch cloned chisel-bootcamp (pin 1fdc4d1), riscv-arch-test (ACT4 pin 70907fc6), rv32emu v1.3 and Sail 0.16; make rv32emu built the reference emulator.
- make check-deps passes: Verilator 5.054, sbt 1.13.1, xPack GNU RISC-V Embedded GCC 15.2.0, mise 2026.10.25 with Ruby 3.4.11 / Bundler / uv 0.13.4 for ACT4.
- make check-bootcamp passes: 13 bootcamp specs, 64 tests succeeded; the seven Module 5 files and the notebook cells are done.
- make my-params prints the assigned values:

| Question | Parameter | Value |
|---|---|---|
| T1.Q1 | UART_DIVIDER | 12 |
| T1.Q2 | RAM_BYTES | 262144 |
| T1.Q3 | LOOPS | 1900,1300 |
| T2.Q1 | QR_TEXT | MYCPU NQ6154015 141 |
| T2.Q2 | LOOPS | 1500 |
| T3.Q2 | TICK_DIVISOR | 51 |
| T4.Q1 | I_WAIT, D_WAIT, VARIANT | 1, 1, Forward |
| T4.Q2 | SEQUENCE | multiply-store (data): mul a1, t1, t1; sw a1, 4(t2) |
| T4.Q3 | COUNTER | mcycle |
| T5.Q1 | BENCHMARK, VARIANT | qrcode-table-M, Forward |
| T5.Q2 | RAM_WAIT, BENCHMARK | 1, qrcode-table-M |
| T5.Q3 | DEVICE | a VGA palette entry |

Predictions were written in notes/t1-q1.md ... notes/t5-q3.md and pushed in commit 37d4bbf before the runs that use the assigned make variables. The code is in commit 1eaedd7. The review note on 1eaedd7 answers the two questions of make review; CI (history, hook tools, review) is green.

## T1: single-cycle RV32I_Zifencei

### What I wrote (short excerpts)

- InstructionFetch.scala: next_pc = Mux(redirect.valid, redirect.bits, pc_plus4); the PC register moves only when commit is true, so an instruction waiting for a device or halting leaves the PC unchanged.
- InstructionDecode.scala: is_fence_i accepts opcode 0001111 with funct3 = 1; d.legal = ctrl.legal || is_fence_i; is_kind(k) = ctrl.legal && ctrl.kind === k. The 1.3 bug was rd_source = Link only for JAL; JALR also writes the link (pc + 4), so I made it Mux(d.jal || d.jalr, Link, ...).
- Execute.scala: transfers = jal || jalr || (branch && taken); target = Mux(jalr, alu.out & 0xfffffffe, alu.out); redirect only if transfers and !target_misaligned.
- MemoryAccess.scala: misaligned = load/store with an odd byte or a halfword at offset 1/3; access = (load||store) && !misaligned; dmem.req.valid = enable && access; done = !access || dmem.resp.valid; lane_strobe and lane_data implement little-endian byte lanes and byte-extended data.
- DataBus.scala (1.7 bug): resp.valid = Mux1H(select, devices.map(_.resp.valid)); before the fix it was req.valid, so a full UART FIFO was treated as answered and a write could be lost.
- WriteBack.scala: value = MuxLookup(rd_source, alu_result) with Load and Link; changes = commit && rd_write && rd =/= 0.
- CPU.scala: stage priorities (fetch fault, illegal/ecall/ebreak, misaligned/halt cause, memory fault) and the retire record (pc/next, rd/value, memory access fields) gated by !halts.

Code: https://github.com/Suzu1Dev/ca2026-mycpu/blob/1eaedd7/1-single-cycle/src/main/scala/mycpu/singlecycle/

### Tests (make test)

~~~text
[info] Tests: succeeded 60, failed 0, canceled 0, ignored 0, pending 0
[info] All tests passed.
[success] Total time: 145 s
~~~

Additional checks: make test-riscv-tests passed (Tests: succeeded 1, failed 0 — the single RiscvTestsSpec runs the 40 rv32ui tests); make test-riscv-tests MUTANT=sra failed as required (1 TEST FAILED); make check-uart passed (62 bytes echoed in order on both consoles); make test-programs and make check-rv32emu passed every program after the custom question programs were moved out of software/programs (the first runs reported only the missing MANIFEST lines of those extra programs and all real programs PASS). T1 has no ACT4 run.

### Benchmark report, build/bench/t1.csv (make bench)

| variant | arch | benchmark | cycles | instret | cpi | score |
|---|---|---|---|---|---|---|
| single-cycle | rv32i | dhrystone | 244583 | 244582 | 1.000 | 1163 |
| single-cycle | rv32i | duremark | 1909742 | 1909844 | 1.000 | 10472 |
| single-cycle | rv32i | qrcode-table-L | 1071315 | 1071306 | 1.000 | - |
| single-cycle | rv32i | qrcode-table-M | 1061134 | 1061125 | 1.000 | - |
| single-cycle | rv32i | qrcode-table-Q | 1455952 | 1455943 | 1.000 | - |
| single-cycle | rv32i | qrcode-table-H | 1881639 | 1881630 | 1.000 | - |
| single-cycle | rv32i | qrcode-bitwise-L | 1136205 | 1136196 | 1.000 | - |
| single-cycle | rv32i | qrcode-bitwise-M | 1170105 | 1170096 | 1.000 | - |
| single-cycle | rv32i | qrcode-bitwise-Q | 1576484 | 1576475 | 1.000 | - |
| single-cycle | rv32i | qrcode-bitwise-H | 1972512 | 1972503 | 1.000 | - |

T1 is single-cycle: CPI is 1.000 in every row and cycles equal instret (the small differences between cycles and instret in duremark/qrcode are the marker-window effects described in the README: DureMark sums three timed sections while Instret counts once around all of them; the QR encoder reads CYCLE outside its two INSTRET reads).

### Exercises 1.3 and 1.7 explained

- 1.3 (JALR link): the contract is that an indirect jump both writes the old pc + 4 to rd and jumps to (rs1 + imm) with bit 0 cleared. The decoder classified only JAL as Link, so JALR wrote the ALU target instead of the return address. The fix is rd_source = Mux(d.load, Load, Mux(d.jal || d.jalr, Link, Alu)). Evidence: the T1 Q2 retire log below shows the halt record with pc=80000194 inst=00912a23 (sw s1,20(sp)) next=80000194 rd=0 val=00000000 mem=- halt=5 and idle 1: the store is not performed (mem=-) and the PC does not advance; the trap record carries halt=5, and the harness exits 69.
- 1.7 (DataBus response valid): the contract says a request reaches exactly the addressed device and that device's answer (ready, resp) goes back. The original line resp.valid = io.core.req.valid assumed every selected device answers in the same cycle, which is false for the UART when its FIFO is full. With Mux1H(select, devices.resp.valid) the core holds the request until the UART actually answers. The same wait makes the T1 UART test pass (make check-uart PASS); without it a write to a full FIFO would be acknowledged early and a character lost.
- Cycle walk-through of the Q2 fault record (our own +retire-log): cycle 820 is the record at pc=0x80000194, instruction 0x00912a23 = sw s1,20(sp). main did addi sp,sp,-32 in the previous record so sp = 0x803fffe0 and the store address is 0x803ffff4, above the 256 KiB RAM (0x80000000-0x8003ffff). DataBus selects no device, answers error=true, the CPU raises halt cause 5 (bad address), mem=- because no access was performed, next equals pc, and the harness stops with exit 64+5 = 69 after 820 cycles and 819 retired instructions (the halt record adds no instret).

### T1 Q1: the UART as console (UART_DIVIDER = 12)

Prediction (notes/t1-q1.md): the polling loop in software/runtime/uart.c plus 232 output bytes at 120 cycles per byte would fill the 8-entry FIFO and stall the core; I predicted cycles > instret and roughly 40,000-42,000 cycles.

Measurement:

| Run | cycles | instret | difference |
|---|---:|---:|---:|
| strings, SimCtrl console (UART_DIVIDER=12 model) | 33,624 | 33,624 | 0 |
| strings, UART console, UART_DIVIDER=12 | 48,847 | 48,847 | 0 |
| strings, UART console, UART_DIVIDER=24 | 72,094 | 72,094 | 0 |

Commands: make -C ../software strings CONSOLE_UART=1 BUILD=../build/uart; make sim UART_DIVIDER=12 ELF=../build/uart/sw/mycpu/rv32i/strings.elf (and UART_DIVIDER=24, built with make sim which rebuilds the model).

Comparison with the prediction: cycles stays equal to instret at both dividers, so the core never waits for the UART. The program does wait, but in software: uart_putc reads STATUS in a loop, and every extra poll retires instructions instead of stalling the core. The extra instructions over the SimCtrl build are 15,223 at divider 12 (65.6 per byte) and 38,470 at divider 24 (165.8 per byte); at divider 24 the TX FIFO fills more often and the polling loop spins more, which is why instret rises. The earlier prediction was wrong because I assumed the 232-byte output was bursty enough to fill the FIFO at divider 12; in fact printf's work between characters is about 145 cycles per byte at divider 12, so the transmitter keeps up except during short bursts absorbed by the 9-byte FIFO+shift register.

A program that writes TXDATA without reading STATUS: a full-strobe write while the FIFO is full is held by the UART (req.ready and resp.valid stay low until an entry frees), so the core stalls (cycles > instret) and still prints every character. Whether every character is printed is decided by 1.6 (done = !access || dmem.resp.valid), 1.7 (DataBus returns the device's resp.valid instead of req.valid) and 1.1/1.10 (commit holds the PC until done).

### T1 Q2: a smaller RAM (RAM_BYTES = 262144)

Prediction (notes/t1-q2.md): link.ld defines __stack_top = 0x80000000 + 4M = 0x80400000 regardless of RAM_BYTES; with 256 KiB of RAM the first stack store falls outside RAM, DataBus answers error, the core faults with BadAddress (cause 5), exit 69.

Measurement: make sim RAM_BYTES=262144 ELF=../build/sw/mycpu/rv32i/quicksort.elf SIM_ARGS=+retire-log=/tmp/hw3-q/t1q2_fault.log produced:

~~~text
sim: halted: cause=5 (bad-address) pc=0x80000194 cycles=820 instret=819
~~~

harness exit code 69 (make reports Error 69). The last lines of the retire log are:

~~~text
pc=80000194 inst=00912a23 next=80000194 rd=0 val=00000000 mem=- csr=- trap=- halt=5 mip=-
idle 1
end cycles=820 instret=819 halt=5
~~~

Explanation: 0x80000194 is sw s1,20(sp) in main, the first stack store after addi sp,sp,-32. sp came from crt0's la sp,__stack_top with __stack_top = 0x80400000 from link.ld (LENGTH = 4M), so the address is 0x803fffe0 + 20 = 0x803ffff4. DataBus has no region for it and returns error = true; CPU maps the memory fault to BadAddress (stage 3 of stage_cause) and halt cause 5; the store is not performed (mem=-), the PC stays at 0x80000194 (next=pc), and the instruction counts as a halt record without incrementing instret (820 cycles, 819 instructions). The idle 1 is the harness reset cycle before the run.

Smallest change outside the RTL: in software/runtime/link.ld change LENGTH = 4M to LENGTH = 256K (then __stack_top = 0x80040000, __heap_end = 0x80030000). Rebuilding quicksort with that script and running it on the same RAM_BYTES=262144 model gives:

~~~text
sorted=1 checksum=0xbbb77bac
cycles=31237 instret=31237
~~~

exit 0. I restored link.ld afterwards.

### T1 Q3: counting loops (LOOPS = 1900, 1300)

Prediction (notes/t1-q3.md): Dhrystone's per-loop cost is constant and the measured region has a constant outside-the-loop part; the perf CYCLE window is one instruction longer than the INSTRET window because of the read order.

| LOOPS | harness cycles | perf: cycles | perf: instret | perf: cycles/loop | CYCLE_LO read (cycle, value) | INSTRET_LO read (cycle, value) |
|---:|---:|---:|---:|---:|---|---|
| 1900 | 961,971 | 929,183 | 929,182 | 489 | 11052, 0x2b2b (11051) | 11092, 0x2b53 (11091) |
| 1300 | 668,403 | 635,783 | 635,782 | 489 | 11052, 0x2b2b | 11092, 0x2b53 |

From the two measurements: (929,183 - 635,783) / (1900 - 1300) = 293,400 / 600 = 489.0 cycles per loop; outside the loop = 929,183 - 1900*489 = 83 cycles (and 635,783 - 1300*489 = 83). This matches the perf: cycles/loop 489 line. The whole-run slope is (961,971 - 668,403)/600 = 489.28 cycles per loop, the difference from 489 being the Dhrystone printing/checking work outside the perf region.

Why perf cycles - perf instret = 1: at the start, the retire log shows the SimCtrl CYCLE_LO read (0x10001008) at cycle 11052 and the INSTRET_LO read (0x10001010) at cycle 11092 — 40 records apart. At the stop, CYCLE_LO is read at cycle 940235 (value 0xe58ca = 940234) and INSTRET_LO at cycle 940274 (value 0xe58f1 = 940273) — 39 records apart. CYCLE_window = 940234 - 11051 = 929183 cycles; INSTRET_window = 940273 - 11091 = 929182 instructions. Every cycle of the single-cycle core retires one instruction, so the difference is exactly the 40 - 39 = 1 extra record caught by CYCLE at the start; it does not depend on LOOPS.

## T2: RV32IM, multiplier and divider

### What I wrote (short excerpts)

- Decode.scala: the M rows use mPattern(funct3) = BitPat("b0000001") ## any(10) ## BitPat(funct3.U(3.W)) ## any(5) ## BitPat(Opcode.Op); mulRow/divRow set rdWrite and ResultSource.Mul/Div.
- Multiplier.scala: 33-bit signed operands (signedA = op =/= Mulhu, signedB = op === Mul || op === Mulh) multiplied as SInt; low 32 bits for MUL, bits 63..32 for the three high operations.
- Divider.scala: overflow = is_signed && quotient === 0x80000000 && divisor.andR; special_quotient = Mux(divide_by_zero, 0xffffffff, quotient), special_remainder = Mux(divide_by_zero, quotient/dividend, 0); Setup negates operands; Iterate uses shifted = Cat(remainder(30,0), quotient(31)), diff = shifted -& divisor (33 bits) and advance(fits, diff(31,0)) for the restoring trial subtract; count 0..31 and last_step = count === 31; Finish announces resp.valid, kill returns to Idle.
- Execute.scala: divider.io.req.valid = valid && m.div; done = !m.div || divider.io.resp.valid; result MuxLookup between ALU, multiplier and divider.
- The 2.6 find-the-bug was in the divider's response path (completes waited on the wrong condition); with the state machine above the div/rem tests and DivMutantSpec pass.

Code: https://github.com/Suzu1Dev/ca2026-mycpu/blob/1eaedd7/2-rv32im/src/main/scala/mycpu/rv32im/

### Tests (make test)

~~~text
[info] Tests: succeeded 70, failed 0, canceled 0, ignored 0, pending 0
[info] All tests passed.
[success] Total time: 156 s
~~~

make test-riscv-tests passed (1 spec, 40 rv32ui + 8 rv32um tests); make test-riscv-tests MUTANT=no-sign-fix failed as required (1 TEST FAILED); make check-uart passed (62 bytes on both consoles, cycles 16,731/11,768); T2 has no ACT4 run.

### Benchmark report, build/bench/t2.csv (make bench, both divider latencies)

| variant | arch | benchmark | cycles | instret | cpi | score |
|---|---|---|---|---|---|---|
| div34 | rv32i | dhrystone | 244583 | 244582 | 1.000 | 1163 |
| div34 | rv32i | duremark | 1909742 | 1909844 | 1.000 | 10472 |
| div34 | rv32i | qrcode-table-L | 1071315 | 1071306 | 1.000 | - |
| div34 | rv32i | qrcode-table-M | 1061134 | 1061125 | 1.000 | - |
| div34 | rv32i | qrcode-table-Q | 1455952 | 1455943 | 1.000 | - |
| div34 | rv32i | qrcode-table-H | 1881639 | 1881630 | 1.000 | - |
| div34 | rv32i | qrcode-bitwise-L | 1136205 | 1136196 | 1.000 | - |
| div34 | rv32i | qrcode-bitwise-M | 1170105 | 1170096 | 1.000 | - |
| div34 | rv32i | qrcode-bitwise-Q | 1576484 | 1576475 | 1.000 | - |
| div34 | rv32i | qrcode-bitwise-H | 1972512 | 1972503 | 1.000 | - |
| div34 | rv32im | dhrystone | 243083 | 243082 | 1.000 | 1170 |
| div34 | rv32im | duremark | 921043 | 921145 | 1.000 | 21714 |
| div34 | rv32im | qrcode-table-L | 722306 | 630123 | 1.146 | - |
| div34 | rv32im | qrcode-table-M | 730274 | 637717 | 1.145 | - |
| div34 | rv32im | qrcode-table-Q | 959320 | 825487 | 1.162 | - |
| div34 | rv32im | qrcode-table-H | 1200144 | 1023199 | 1.173 | - |
| div34 | rv32im | qrcode-bitwise-L | 787187 | 695004 | 1.133 | - |
| div34 | rv32im | qrcode-bitwise-M | 839236 | 746679 | 1.124 | - |
| div34 | rv32im | qrcode-bitwise-Q | 1079847 | 946014 | 1.141 | - |
| div34 | rv32im | qrcode-bitwise-H | 1291021 | 1114076 | 1.159 | - |
| div66 | rv32im | dhrystone | 243083 | 243082 | 1.000 | 1170 |
| div66 | rv32im | duremark | 921043 | 921145 | 1.000 | 21714 |
| div66 | rv32im | qrcode-table-L | 809058 | 630123 | 1.284 | - |
| div66 | rv32im | qrcode-table-M | 817378 | 637717 | 1.282 | - |
| div66 | rv32im | qrcode-table-Q | 1085272 | 825487 | 1.315 | - |
| div66 | rv32im | qrcode-table-H | 1366672 | 1023199 | 1.336 | - |
| div66 | rv32im | qrcode-bitwise-L | 873939 | 695004 | 1.257 | - |
| div66 | rv32im | qrcode-bitwise-M | 926340 | 746679 | 1.241 | - |
| div66 | rv32im | qrcode-bitwise-Q | 1205799 | 946014 | 1.275 | - |
| div66 | rv32im | qrcode-bitwise-H | 1457549 | 1114076 | 1.308 | - |

The three configurations are div34/rv32i, div34/rv32im and div66/rv32im. rv32i Dhrystone and DureMark have CPI 1.000. With M, DureMark uses few divisions (CPI 1.000), while the QR encoder (many divisions) rises from CPI 1.146 to 1.284 at 66 cycles: the extra 32 cycles per division on the same instret. QR table-L has 1,200,144 cycles at 34 (make bench table) and 1,366,672 at 66; qrcode-table-H 1,200,144 -> 1,366,672 in the README's numbers; our own t2.csv rows are in the table above.

### Exercises 2.2 and 2.5 explained

- 2.2 (shared multiplier): the contract is that one multiplier serves MUL, MULH, MULHSU and MULHU. The 33-bit signed representation copies the sign bit only when that operand is signed, so an unsigned 0xffffffff becomes +4294967295 instead of -1; taking product bits 63..32 then gives the high word for all three signedness combinations. Example: 0xffffffff * 0x80000000 gives high words 0 (signed-signed), 0xffffffff (signed-unsigned) and 0x7fffffff (unsigned-unsigned); checking only the low 32 bits cannot separate them, which is why the MModelSpec corner tests fail if the sign bit is lost.
- 2.5 (division request and response): the divider accepts a request in the Idle cycle (req.ready = !kill && !busy), sets busy at the same edge, spends Setup + 32 Iterate cycles, then raises resp.valid in Finish for one cycle. The retire log of the first rem in the T2 Q1 run shows exactly this: cycles 12817..12850 are idle 34 (the dividers busy cycles), and at cycle 12851 the rem at 0x80000d84 retires with its result in rd (then the next instruction at 12852). So request accepted at 12817, response at 12851 (Finish), 35 cycles including the retiring cycle; kill returns to Idle so an interrupted division writes nothing.

### Quiz routines (software/programs/quiz-*/routines.S)

quiz-check: RV32I only, all routines defined, all correct. make -C 1-single-cycle quiz reports quiz score on task 1: 100.0 / 100. make quiz-score reports 100.0 on T4 and T5 Stall, Forward and EarlyBranch (lowest of 6 models: 100.0 / 100). From the task-1 report:

| Program | Routine | insn | cycles | target (base/best/compiled) | result |
|---|---|---:|---:|---|---|
| quiz-arith | mulu | 12,454 | 12,454 | 17,497 / 12,649 / 34,119 | best |
| quiz-arith | qmul15 | 11,978 | 11,978 | 19,045 / 12,946 / 98,786 | best |
| quiz-arith | udivmod | 16,413 | 16,413 | 32,964 / 18,993 / 51,132 | best |
| quiz-arith | isqrt | 11,152 | 11,152 | 17,446 / 12,040 / 28,798 | best |
| quiz-arith | clz5 | 2,288 | 2,288 | 3,395 / 2,295 / 32,254 | best |
| quiz-arith | smin | 1,150 | 1,150 | correctness only share (compiled C equals reference) | correct |
| quiz-sine | f32_to_bf16 | 1,532 | 1,532 | 1,532 / 1,532 / 2,888 | best |
| quiz-sine | mulq15 | 6,391 | 6,391 | 12,788 / 6,391 / 23,458 | best |
| quiz-sine | sinq | 8,637 | 8,637 | 79,538 / 28,492 / 147,543 | best |
| quiz-sine | fold | 1,822 | 1,822 | correctness only share (1,822 below base 2,301 but compiled 2,204 is within 105% of 2,111) | correct |
| quiz-nn | rank | 1,534 | 1,534 | 3,262 / 1,534 / 14,398 | best |
| quiz-nn | slot | 1,342 | 1,342 | 1,726 / 1,342 / 10,558 | best |
| quiz-nn | state_copy | 13,726 | 13,726 | 38,398 / 15,358 / 53,566 | best |
| quiz-nn | mul16 | 6,590 | 6,590 | 21,694 / 6,521 / 34,134 | best |
| quiz-nn | net | 247,686 | 247,686 | 572,352 / 253,997 / 450,075 | best |
| quiz-nn | dfs | 52,762 | 52,762 | 80,776 / 52,762 / 57,111 | best |
| quiz-enc | mk_b | 3,453 | 3,453 | 4,413 / 3,645 / 3,837 | best |
| quiz-enc | mk_j | 2,493 | 2,493 | 3,837 / 2,685 / 3,261 | best |
| quiz-enc | mk_i, mk_s, mk_u | 1,917 / 2,685 / 1,149 | same | correctness-only shares | correct |

Every routine is base RV32I (no M, no CSR, no ecall), keeps s0-s11 and sp, and the single-cycle core gives cycles = instret = CPI 1.000. The cost choices that matter: qmul15/mul16 use shift-add without a multiplier, udivmod runs a bitwise restoring loop at 16,413 cycles, isqrt uses a bit-by-bit candidate test, and the early-exit clz5 (2,288 cycles) beats the base target; sinq/fold use Q15 fixed point arithmetic, while net is dominated by its neural-network loop (247,686 cycles).

### T2 Q1: counting divisions without looking at them

Commands: make -C ../software qrcode ARCH=rv32im QR_TEXT='MYCPU NQ6154015 141' BUILD=../build/q1; make sim ELF=../build/q1/sw/mycpu/rv32im/qrcode.elf SIM_ARGS=+retire-log=...; same with DIV_LATENCY=66.

| Model | whole-run cycles | whole-run instret | cycles - instret | (cycles - instret)/latency |
|---|---:|---:|---:|---:|
| DIV_LATENCY=34 | 3,213,553 | 2,764,141 | 449,412 | 449,412 / 34 = 13,218 |
| DIV_LATENCY=66 | 3,636,837 | 2,764,185 | 872,652 | 872,652 / 66 = 13,222 |

Each normal division costs latency idle cycles plus its own retire cycle; special cases (divide by zero and signed overflow) finish in the Setup cycle and cost no latency idle cycles. Both quotients are exact integers, so no special case occurred in either run: 13,218 divisions in the 34-cycle run and 13,222 in the 66-cycle run, 0 special cases. Confirming with the retire logs: the 34 log has 13,218 div/divu/rem/remu instructions (div 1,673; divu 38; rem 11,469; remu 38; operand check: no divisor 0 and no 0x80000000 / -1 overflow); the 66 log has 13,222 (div 1,673; divu 40; rem 11,469; remu 40). instret DOES differ by 44 instructions between the models. Reason: the qrcode program prints perf lines containing cycle counts; the 66-cycle run prints larger numbers, so two lines gain a decimal digit (ecc=L cycles=963924 -> 1090036 and ecc=M cycles=945290 -> 1062602, each 6 -> 7 digits). printf's decimal conversion retires extra instructions (44) and executes 4 extra divu/remu instructions (2 extra for each of the two lines), which is exactly the +4 divisions seen in the log.

### T2 Q2: when is libgcc faster than the divider?

Commands: make -C ../software dhrystone LOOPS=1500 ARCH=rv32i BUILD=../build/q2i (and ARCH=rv32im BUILD=../build/q2m); make sim ARCH=rv32i ELF=../build/q2i/sw/mycpu/rv32i/dhrystone.elf SIM_ARGS=+retire-log=...

| Build | perf: cycles | harness cycles | perf: instret | harness instret | cycles - instret |
|---|---:|---:|---:|---:|---:|
| rv32i (libgcc) | 733,583 | 766,283 | 733,582 | 766,283 | 0 |
| rv32im (hardware M) | 729,083 | 758,271 | 729,082 | 756,707 | 1,564 = 46 x 34 |

The rv32im log has 46 division instructions (34 cycles each = 1,564 stall cycles) and perf cycles drop only by 4,500 (0.61%). Most of Dhrystone's time is integer ALU work, memory accesses and printf, not division; replacing 46 hardware divisions (1,564 cycles) saves only 4,500 cycles over libgcc (6,440 instructions in the __udivsi3/__umodsi3/__divsi3 blocks of the rv32i log, many of them for printf's decimal conversion). One rv32im example from the log: divu at 0x80001bec computes 23,330,656 / 48,000 = 486 with remu 2,656 at 0x80001bf8 (operands read from the records before). The corresponding long division in the rv32i log computes 53,357,996 / 45,848: __hidden___udivsi3 (called by __umodsi3) retires 110 instructions for the udivsi3 part and the __umodsi3 wrapper adds up to 114 instructions; the smaller division 814 / 45,848 retires only 12 instructions. A pair where libgcc is faster than the divider: 814 / 45,848 (or 7 / 100, any dividend < divisor, quotient 0): __hidden___udivsi3 takes 12 instructions (12 cycles) versus the hardware divider's fixed 34 busy cycles. The deciding property is the size of the quotient (number of significant bits): libgcc's shift-subtract loop runs as many iterations as the quotient has bits and skips when dividend < divisor, while the hardware restoring divider always runs its 32 iterations (34 busy cycles) except for the special cases.

### T2 Q3: one division under the microscope

Chosen division: the first rem in the Q1 run, rem t1,s11,a7 at 0x80000d84 of qrcode. From the retire log of the 34-cycle run: records 12814..12816 are the three instructions before it (0x80000d78 sb, 0x80000d7c addi, 0x80000d80 bne), then cycles 12817..12850 are idle 34 while the divider is busy, and at cycle 12851 the rem retires writing rd 6. The request is accepted at cycle 12817 (the first busy cycle), the divider runs Setup + 32 iterations, and resp.valid / the retiring record is cycle 12851; the PC stays at 0x80000d84 and reg_wen is low during all 34 idle cycles, then high for the retiring record. In the waveform (SIM_ARGS="+trace=q3.fst +trace-start=12800") the divider's quotient/remainder registers hold the trial subtraction values after Setup and after each of the first two iterations (remainder invariant: remainder/quotient upper bits = dividend prefix, low count bits = quotient so far). If completes did not wait for the execute stage, the instruction would retire before resp.valid and DivSpec/CoSim would report the first mismatch on the very next instruction (the consumer reads a stale t1); the stall would not appear in the retire log.

## T3: Zicsr, traps, interrupts, counters and CLINT

### What I wrote (short excerpts)

- CsrFile.scala: CSR write data MuxLookup (Rs: rdata | operand, Rc: rdata & ~operand); writes = opt === Rw || rs1 =/= 0; readOnly = addr(11,10).andR; illegal = cmd.valid && (!exists || (writes && readOnly)); csr.write gated by !trap_taken. Counters: 64-bit mcycle/minstret/mhpmcounter with write-to-low/high halves (offset +0x80), inhibit mask; irq priority external > software > timer, wake = any locally enabled pending source, valid = wake && mstatus.MIE; mtvec vectored: base + cause*4 when interrupt and mode 1, else base. Trap entry writes mepc/mcause/mtval, sets MPIE = MIE, MIE = 0; mret restores MIE = MPIE and sets MPIE = 1.
- Clint.scala: afterWrite(old, lo, hi) updates each 32-bit half independently; mtime := afterWrite(mtime) + tick; mtimecmp likewise; io.mtip := mtime >= mtimecmp.
- CPU.scala: take_interrupt = active && irq.valid && !wfi_waiting; execute.kill = take_interrupt; waitForWake = fetched && wfi && !irq.wake; completes = fetched && !take_interrupt && execute.done && memory.done && !waitForWake; trap = take_interrupt || (completes && exception.valid); commit = completes && !trap; the exception cause PriorityMux includes fetch fault, illegal, ebreak, ecall, target misaligned, misaligned, load/store access fault.

Code: https://github.com/Suzu1Dev/ca2026-mycpu/blob/1eaedd7/3-csr-trap/src/main/scala/mycpu/csrtrap/

### Tests (make test)

~~~text
[info] Tests: succeeded 141, failed 0, canceled 0, ignored 0, pending 0
[info] All tests passed.
[success] Total time: 284 s
~~~

make test-riscv-tests passed (1 spec, rv32ui + rv32um + t3mi); make check-uart passed (62 bytes in order). T3 has make act4 (ACT4 4.1.x, 101 tests) not repeated here; the run matrix report is the authors specification and our task tests include the same architecture behaviour.

### Benchmark report, build/bench/t3.csv (make bench)

| variant | arch | benchmark | cycles | instret | cpi | hpm1 | hpm4 | hpm5 | hpm8 |
|---|---|---|---|---|---|---|---|---|---|
| div34 | rv32i_zicsr | dhrystone | 244521 | 244520 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | duremark | 1909733 | 1909832 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-table-L | 1071313 | 1071305 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-table-M | 1061132 | 1061124 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-table-Q | 1455950 | 1455942 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-table-H | 1881637 | 1881629 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-bitwise-L | 1136203 | 1136195 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-bitwise-M | 1170103 | 1170095 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-bitwise-Q | 1576482 | 1576474 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32i_zicsr | qrcode-bitwise-H | 1972510 | 1972502 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | dhrystone | 243021 | 243020 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | duremark | 921034 | 921133 | 1.000 | 0 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-table-L | 722304 | 630122 | 1.146 | 92174 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-table-M | 730272 | 637716 | 1.145 | 92548 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-table-Q | 959318 | 825486 | 1.162 | 133824 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-table-H | 1200142 | 1023198 | 1.173 | 176936 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-bitwise-L | 787185 | 695003 | 1.133 | 92174 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-bitwise-M | 839234 | 746678 | 1.124 | 92548 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-bitwise-Q | 1079845 | 946013 | 1.141 | 133824 | 0 | 0 | 0 |
| div34 | rv32im_zicsr | qrcode-bitwise-H | 1291019 | 1114075 | 1.159 | 176936 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | dhrystone | 243021 | 243020 | 1.000 | 0 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | duremark | 921034 | 921133 | 1.000 | 0 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-table-L | 809056 | 630122 | 1.284 | 178926 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-table-M | 817376 | 637716 | 1.282 | 179652 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-table-Q | 1085270 | 825486 | 1.315 | 259776 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-table-H | 1366670 | 1023198 | 1.336 | 343464 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-bitwise-L | 873937 | 695003 | 1.257 | 178926 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-bitwise-M | 926338 | 746678 | 1.241 | 179652 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-bitwise-Q | 1205797 | 946013 | 1.275 | 259776 | 0 | 0 | 0 |
| div66 | rv32im_zicsr | qrcode-bitwise-H | 1457547 | 1114075 | 1.308 | 343464 | 0 | 0 | 0 |

### Exercises 3.1/3.3 and 3.5 explained

- 3.1/3.3 (write intent and interrupt priority): CSRRS/CSRRC with rs1 = x0 must read without writing a read-only CSR, while a nonzero rs1 expresses write intent even if the value happens to be zero. writes = cmd.op === CsrOp.Rw || cmd.rs1 =/= 0.U captures that; illegal = cmd.valid && (!exists || (writes && addr(11,10).andR)); io.csr.write = cmd.valid && writes && !illegal && !trap_taken. Without the rs1 =/= 0 term a read-only CSR could be written or a legal read could trap.
- Interrupt wake/priority: wake = external || software || timer (each pending && locally enabled); valid = wake && mstatus_mie; cause selects external (MEI) first, then software (MSI), then timer (MTI). mtvec vectored handling computes base + cause*4 only for interrupts when mode = 1. The separate per-source gates avoid unused pending-bit holes that strict lint flags.
- 3.5 (counter check): a 64-bit counter takes a low-half write (offset +0x80) or high-half write; it increments on pulse && !mcountinhibit(n), where event 0 pulses every cycle, event 2 on instruction retire, and HPM events use the classifier pulses. This is what makes mcycle - minstret = hpm1 + hpm4 + hpm5 + hpm6 + hpm7 + hpm8 exact in T4/T5 and what our T3 Q3 partition check verifies.
- Evidence: the T3 Q1 retire log below: trap record at cycle 7712 pc=80000248 inst=00000000 trap=80000007:00000000 mip=00000080 is a timer interrupt that does not retire an instruction; the handler begins at 0x80000044 and ends with mret at cycle 7780 (next=80000248), then the interrupted divu restarts. The record does not change instret (40,558 records vs 40,550 instret, the 8 difference being the 8 trap records), which is the precise-trap rule of exercise 3.7.

### T3 Q1: where the timer lands

Program: copied irqtrap to experiments/programs/irqdiv/main.c (later moved out of software/programs so the harness checks do not require a MANIFEST line) and added a division to the checksum loop: sum += x / divisor7, where divisor7 is a volatile uint32_t holding 7 (the volatile keeps GCC 15 from replacing /7 with a magic multiply and makes a real divu at 0x80000248); PERIOD stays 1500, TICKS 6. Command: make -C ../software irqdiv ARCH=rv32im_zicsr; make sim ELF=../build/sw/mycpu/rv32im_zicsr/irqdiv.elf SIM_ARGS=+retire-log=/tmp/hw3-q/t3q1.log.

Result: checksum ee09d505, ticks 6, wfi 2 more ticks, mie 00000000 mip.MTIP 1 bad causes 0, perf 6 of 8 ticks landed in the checksum, cycles=146,561 instret=40,550. The 8 interrupt records (cause 0x80000007, mip 0x80) are:

| # | mtime reaches mtimecmp (cycle) | interrupt record cycle | interrupted instruction (pc, text) |
|---:|---:|---:|---|
| 1 | 1555 | 1556 | 0x80000234 srli a3,a1,0x1b |
| 2 | 3094 | 3095 | 0x8000022c mul a5,a5,a2 |
| 3 | 4633 | 4634 | 0x80000254 add a1,a3,a4 |
| 4 | 6172 | 6173 | 0x8000024c srli a4,a5,0x9 |
| 5 | 7711 | 7712 | 0x80000248 divu a3,a5,a4  (in a division) |
| 6 | 9250 | 9251 | 0x80000240 addi s0,s0,-1 |
| 7 | 141,513 | 141,514 | 0x800002ec (wfi wake) |
| 8 | 143,051 | 143,052 | 0x800002ec (wfi wake) |

The threshold cycles come from the CLINT reads in the handler: e.g. after interrupt 1 the handler reads mtime low = 0x63a = 1594 at cycle 1595 and writes mtimecmp = 0x63a + 1500 = 0xc16 = 3094 at cycle 1605, and the next interrupt record is at cycle 3095. Interrupt 5 is the division case: cycles 7679..7711 are idle 33 while the divu is in progress; the trap record at 7712 replaces its retire record (so the divu is killed and writes no rd), the handler runs from 7713 to the mret at 7780 (next=0x80000248), then cycles 7781..7814 are idle 34 and the re-executed divu retires at 7815 with rd=13 val=1cfed615. So 33 cycles of that division were lost, and after mret the division took its full 34 busy cycles (35 cycles from mret to the retire record at 7815).

Whole-run accounting of cycles - instret = 146,561 - 40,550 = 106,011: idle cycles = 106,003 plus 8 trap records = 106,011. The idle cycles are: 3,000 retired checksum divus x 34 = 102,000, plus the 33 lost cycles of the killed divu = 102,033; printf's decimal conversion in the final output executes 30 divu instructions x 34 = 1,020; the two WFI waits are idle 1,485 + 1,465 = 2,950. Sum = 102,033 + 1,020 + 2,950 = 106,003. The 6 checksum interrupts cost their handler instructions (retired normally, so they are in instret, not in cycles-instret) and 6 trap records; the two wfi interrupts add 2 records. This accounts for every cycle.

### T3 Q2: the tick divisor (TICK_DIVISOR = 51)

Prediction (notes/t3-q2.md): mtime ticks every 51 cycles instead of every cycle; PERIOD 1500 ticks means one interrupt every 1,500 x 51 = 76,500 cycles; 8 ticks (6 busy-wait ticks + 2 WFI ticks) -> about 612,000-614,000 cycles, checksum finishes before the first tick so 0 of 8 ticks land in the checksum, and the busy wait and the two WFIs dominate cycles - instret.

Commands: make sim ELF=../build/sw/mycpu/rv32im_zicsr/irqtrap.elf (default model); make sim TICK_DIVISOR=51 ELF=... (builds build/t3-tick51 model); same for perf.elf.

| Run | default (TICK_DIVISOR=1) | TICK_DIVISOR=51 |
|---|---:|---:|
| irqtrap cycles | 35,528 | 615,972 |
| irqtrap instret | 31,550 | 462,082 |
| irqtrap perf line | 6 of 8 ticks landed in the checksum | 0 of 8 ticks landed in the checksum |
| perf cycles / instret / events | identical output | identical output |

Output lines that change: only the perf line (6 -> 0 ticks in checksum) and the final cycles= / instret= numbers. The checksum (88080046), ticks (6), wfi line and mie/mip/bad causes lines are identical. Measured cycles 615,972 compared with the prediction: +3,972 over 612,000, coming from the startup/handler/printing tail after the 8th tick (the 8th tick at 612,000 plus the final ~4,000 cycles of printing and checks). The two WFIs together wait most of 2 x 76,500 = 153,000 cycles while the busy loop while (ticks < 6) spends about 430,000 extra instructions (instret rises from 31,550 to 462,082). perf does not wait for ticks, so its output is unchanged; make cosim-programs TICK_DIVISOR=51 still agrees with the golden model because the golden model is given the same tickDivisor and compares the same retire stream (timing only, architectural effects unchanged).

### T3 Q3: counters around my own code

Program: experiments/programs/q3ctr (copied perf, work() replaced by a loop with a volatile divisor so a real divu is emitted: 32 iterations, each with x = i*2654435761 + acc, acc += x / seven, and a conditional acc ^= x>>3). Command: make sim ELF=../build/sw/mycpu/rv32im_zicsr/q3ctr.elf (and q3ctr2 with a nop before the final freeze). Measured (the run's perf: lines):

| Counter | q3ctr | q3ctr2 (freeze one instruction later) |
|---|---:|---:|
| mcycle | 1,400 | 1,401 |
| minstret | 312 | 313 |
| event 1 divider busy | 1,088 | 1,088 |
| event 2 taken branch/jump | 47 | 47 |
| event 3..8 | 0 | 0 |
| partition holds | 1,400 - 312 = 1,088 = event 1 | 1,401 - 313 = 1,088 = event 1 |

Predict event 2 from the disassembly before the run: the work loop has 32 iterations; the loop's bne at 0x80000130 is taken 31 times and the if (acc & 1) branch at 0x80000128 is taken 16 times, so event 2 = 31 + 16 = 47 (the measured region begins after the release csrw mcountinhibit, so the call and return lie outside it). Counting the retire records of that region confirms 32 divu instructions (event 1 = 32 x 34 = 1,088) and 47 taken control transfers (event 2 = 47). Moving the final csrw mcountinhibit one instruction later (the inserted nop) makes that nop retire before the freeze: mcycle and minstret both rise by 1 (1,400 -> 1,401 and 312 -> 313), while all eight event counters are unchanged (the nop raises no event); the counters therefore measure one extra instruction in the mcycle/minstret pair but no extra classified bubble.

## T4: five-stage pipeline with hazards

### What I wrote (short excerpts)

- Stage.scala: when flush, r.valid := false.B and r.bubble := flushEvent; otherwise on enable r := next. The bubble carries the event (load-use, flush, I-wait, D-wait, etc.) so the HPM classifier can count it when it reaches MEM.
- Hazard.scala: forward = (exDep && ex.late) || (memDep && mem.late && mem.waits); blocked = Stall -> exDep || memDep; Forward -> forward; EarlyBranch -> Mux(id.early, exDep || (memDep && mem.late), forward); stall = id.valid && blocked.
- Fetch.scala: req.valid = active && (outstanding +& queue.io.count) < depth.U; keep = resp.valid && !flush && dropping === 0.U; in_flight = (outstanding +& req.fire) - resp.valid; on flush: pc := redirect.bits, expected_pc := redirect.bits, dropping := in_flight; otherwise req.fire advances pc, keep advances expected_pc, resp.valid with dropping =/= 0 decrements dropping.
- CPU.scala: id_from_mem = if (early) mem_fwd else no_result; serialization for csr/mret/wfi/fence.i (serial_wait, behind_serial gate id_issue); move-to-mem / mem_waiting handling; redirect priority trap > mret > ex_redirect > id_target; flush.io.flushIdEx/ExMem from the bootcamp PipelineFlush; fetch redirect valid = flushIfId || id_redirect.
- Find-the-bug 4.8: a redirect updates dropping to old outstanding + accepted - returned, and a MEM access already sent stays alive until its response (mem_waiting), so an interrupt boundary cannot move while a load/store is waiting.

Code: https://github.com/Suzu1Dev/ca2026-mycpu/blob/1eaedd7/4-pipeline/src/main/scala/mycpu/pipeline/

### Tests (make test)

~~~text
[info] Tests: succeeded 44, failed 0, canceled 0, ignored 0, pending 0
[info] All tests passed.
[success] Total time: 397 s
~~~

make check-uart VARIANT=Forward passed: UART console 62 bytes echoed, cycles=16788 instret=11719; PUTC console cycles=12063 instret=8440. The three pipeline variants, all mutants (list-mutants) and ACT4 were not repeated in this run; make test exercised Stall, Forward and EarlyBranch with directed, random and CoSim tests.

### Benchmark report, build/bench/t4.csv (make bench; rv32im_zicsr rows for Dhrystone and qrcode-table-M/H)

| variant | benchmark | cycles | instret | cpi | hpm_cycles | hpm_instret | hpm1 | hpm2 | hpm4 | hpm5 | hpm6 | hpm7 | hpm8 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stall | dhrystone | 449539 | 243020 | 1.850 | 449587 | 243041 | 0 | 43509 | 119500 | 87018 | 0 | 0 | 28 |
| Stall | qrcode-table-M | 1292152 | 637716 | 2.026 | 1292174 | 637732 | 92548 | 83770 | 394320 | 167540 | 0 | 0 | 34 |
| Stall | qrcode-table-H | 2110318 | 1023198 | 2.062 | 2110340 | 1023214 | 176936 | 134044 | 642068 | 268088 | 0 | 0 | 34 |
| Forward | dhrystone | 341539 | 243020 | 1.405 | 341587 | 243041 | 0 | 43509 | 11500 | 87018 | 0 | 0 | 28 |
| Forward | qrcode-table-M | 941057 | 637716 | 1.476 | 941079 | 637732 | 92548 | 83770 | 43225 | 167540 | 0 | 0 | 34 |
| Forward | qrcode-table-H | 1537199 | 1023198 | 1.502 | 1537221 | 1023214 | 176936 | 134044 | 68949 | 268088 | 0 | 0 | 34 |
| EarlyBranch | dhrystone | 321538 | 243020 | 1.323 | 321582 | 243041 | 0 | 43509 | 35000 | 43509 | 0 | 0 | 32 |
| EarlyBranch | qrcode-table-M | 920466 | 637716 | 1.443 | 920487 | 637732 | 92548 | 83770 | 106402 | 83770 | 0 | 0 | 35 |
| EarlyBranch | qrcode-table-H | 1508608 | 1023198 | 1.474 | 1508629 | 1023214 | 176936 | 134044 | 174400 | 134044 | 0 | 0 | 35 |

The full t4.csv has 60 rows (10 workloads x 3 variants x 2 builds); every row satisfies hpm_cycles - hpm_instret = hpm1 + hpm4 + hpm5 + hpm6 + hpm7 + hpm8 exactly with hpm6 = hpm7 = 0 at zero wait states. For qrcode-table-M, hpm1 = 92,548 divider-busy cycles (0 for Dhrystone), hpm2 = 83,770 redirects, and Forward vs Stall differs in hpm4 (43,225 vs 394,320) with the same hpm5 (167,540). EarlyBranch halves hpm5 to 83,770 and raises hpm4 to 106,402.

### Exercises 4.2 and 4.7 explained

- 4.2 (producer age and operand availability): the Hazard module compares the source registers of the instruction in ID against the destination of the instructions in EX and MEM; exDep/memDep are true only for a matching register number. In Forward only a late result (a load) or a waiting MEM access stalls ID; a result already computed in EX is forwarded (forwarding priority EX/MEM over MEM/WB, x0 never forwarded); Stall blocks on every dependency; EarlyBranch also blocks when the branch in ID needs an EX/MEM operand earlier. In our Q2 log the mul-store pair has 2 idle cycles on Stall (no forwarding: ID must wait until WB), 0 on Forward and EarlyBranch.
- 4.7 (discard exactly the old work after a redirect): Fetch keeps outstanding = requests accepted minus responses returned; on a redirect in_flight = (outstanding + req.fire) - resp.valid is saved into dropping and the queue is emptied; subsequent responses are dropped while dropping =/= 0. If only the old outstanding were dropped, an accepted request on the redirect cycle would later return as a stale instruction; in our Q1 run hpm6 = hpm2 = 43,509 shows exactly one fetch bubble per redirect with I_WAIT = 1 and fetchDepth 4: straight-line code never stalls because latency = I_WAIT + 1 = 2 <= depth 4.

### T4 Q1: wait states (I_WAIT = 1, D_WAIT = 1, Forward, Dhrystone)

Prediction (notes/t4-q1.md, from the published default table): hpm7 = number of RAM data accesses = 96,503 (same as T5's default hpm7 for Dhrystone); hpm6 = one I-side bubble per taken redirect = hpm2 = 43,509; hpm4 = 11,500, hpm5 = 87,018, hpm8 = 28 -> cycles = 243,020 + 11,500 + 87,018 + 43,509 + 96,503 + 28 = 481,578, CPI = 1.982.

Measurement: make bench-one VARIANT=Forward I_WAIT=1 D_WAIT=1 BENCH_OUT=../build/q1.csv:

| Counter | default Forward (t4.csv) | I_WAIT=1, D_WAIT=1 Forward (q1.csv) | change |
|---|---:|---:|---:|
| cycles (marker region) | 341,539 | 481,545 | +140,006 |
| instret | 243,020 | 243,020 | 0 |
| CPI | 1.405 | 1.982 | +0.577 |
| hpm_cycles | 341,587 | 481,599 | +140,012 |
| hpm_instret | 243,041 | 243,041 | 0 |
| hpm1 divider busy | 0 | 0 | 0 |
| hpm2 taken branches | 43,509 | 43,509 | 0 |
| hpm4 load-use stall | 11,500 | 11,500 | 0 |
| hpm5 flush bubble | 87,018 | 87,018 | 0 |
| hpm6 I-side wait | 0 | 43,509 | +43,509 |
| hpm7 D-side wait | 0 | 96,503 | +96,503 |
| hpm8 other | 28 | 28 | 0 |

hpm6 and hpm7 match the prediction exactly (43,509 and 96,503), and the predicted hpm_cycles 481,578 is the measured 481,599 minus the 21-cycle difference between the marker region (instret 243,020) and the hpm window (hpm_instret 243,041). The CPI change is (43,509 + 96,503)/243,020 = 0.576, matching the measured +0.577. Fetch depth: with I_WAIT = 1 a request answers 2 cycles after it is issued (I_WAIT + 1); the fetch unit can issue one request per cycle with fetchDepth >= 2, so fetchDepth = 4 is enough and hpm6 only counts the refill after each redirect (43,509 = hpm2). In general straight-line code needs fetchDepth >= I_WAIT + 1, so depth 4 covers I_WAIT up to 3; beyond that hpm6 would also count straight-line stalls.

### T4 Q2: one hazard, three variants (multiply-store sequence)

Program: experiments/programs/t4seq/main.c: a 16-iteration loop whose body is the assigned pair mul a1, t1, t1; sw a1, 4(t2) followed by addi and bne. Commands: make sim VARIANT=<Stall|Forward|EarlyBranch> ELF=../build/sw/mycpu/rv32im_zicsr/t4seq.elf SIM_ARGS=+retire-log=... . Retire-log excerpts with cycle numbers (first iteration of each variant):

~~~text
Stall:       60 80000068 mul a1,a5,a5   61-62 idle 2   63 8000006c sw a1,4(a3)   64 addi   65-66 idle 2   67 bne   68-69 idle 2   70 next mul
Forward:     47 80000068 mul a1,a5,a5   48 8000006c sw a1,4(a3)   49 addi   50 bne   51-52 idle 2   53 next mul
EarlyBranch: 43 80000068 mul a1,a5,a5   44 8000006c sw a1,4(a3)   45 addi   46 idle 1   47 bne   48 idle 1   49 next mul
~~~

| Variant | cycles of pair mul -> sw | idle cycles of the sequence | run cycles / instret |
|---|---|---:|---:|
| Stall | 60 mul, 63 sw | 2 | 1,306 / 576 |
| Forward | 47 mul, 48 sw | 0 | 1,089 / 576 |
| EarlyBranch | 43 mul, 44 sw | 0 | 1,029 / 576 |

Prediction said 1 stall cycle on Stall and 0 on Forward/EarlyBranch. The measured pair cost on Stall is 2 idle cycles, not 1: without forwarding the store reads its registers in ID, and the multiply result is only written to the register file at the end of WB, two stages after EX, so ID waits two cycles. Forward and EarlyBranch forward from EX/MEM so the pair costs 0. (The other idle cycles in the loop belong to the addi->bne dependency and the taken-branch flush, not to the assigned pair: Forward pays 2 flush bubbles per bne; EarlyBranch replaces one flush bubble with one ID stall; Stall pays 2-cycle flushes plus no-forwarding stalls.)

### T4 Q3: serialization (csrr mcycle every iteration)

Program: experiments/programs/t4csrr/main.c: a 16-iteration loop with csrr %0, mcycle; acc += v; loop branch. Commands: make sim VARIANT=<variant> ELF=../build/sw/mycpu/rv32im_zicsr/t4csrr.elf SIM_ARGS=+retire-log=....

~~~text
Stall:       56 csrr   57-58 idle 2   59 addi   60 add   61 idle 1   62 bne   63-64 idle 2   65 next csrr
Forward:     44 csrr   45-46 idle 2   47 addi   48 add   49 bne   50-51 idle 2   52 next csrr
EarlyBranch: 40 csrr   41-42 idle 2   43 addi   44 add   45 bne   46-47 idle 2   48 next csrr
~~~

| Variant | cycles per loop iteration (4 instructions) | CPI of loop | run cycles / instret |
|---|---:|---:|---:|
| Stall | 9 (2 csrr + 1 add->bne + 2 flush + 4) | 2.25 | 1,099 / 453 |
| Forward | 8 (2 csrr + 2 flush + 4) | 2.00 | 959 / 453 |
| EarlyBranch | 8 (2 csrr + 1 ID stall + 1 flush + 4) | 2.00 | 909 / 453 |

Prediction: each csrr costs 2 "other" cycles of serialization plus the taken-branch cost; the 16-iteration loop is ~8-9 cycles per iteration (CPI 2.0-2.25), and the whole-run CPI includes the printf tail (2.426 / 2.117 / 2.007). The measured 2 idle cycles immediately after every csrr are those serialization bubbles (hpm8 "other", not hpm4). A younger instruction that reads the csrr result (the add) cannot use EX forwarding; it waits for the CSR value to be written back at the end of the pipeline, which is why the wait is a serialization bubble and not a load-use stall: there is no data memory access and the hazard is resolved by the serial_wait/behind_serial gate, not the load-use rule.

## T5: AXI4-Lite system on chip, VGA and devices

### What I wrote (short excerpts)

- Axi4LiteMaster.scala: separate ar_wait/aw_wait/w_wait hold flags so AW and W can complete in different cycles; io.axi.*.valid = live && (wait || start); response error = selected R or B resp =/= Okay.
- Axi4LiteXbar.scala: one-hot hit selects; ar/w ownership registers and ar_none/w_none default responses (DECERR) for unmapped addresses; b_due gated by w_owner; aw.ready/w.ready only when the owner slave is ready.
- Axi4LiteSlave.scala: keeps the last read data (kept) when fresh data is not yet available, so R data holds during backpressure.
- Axi4LiteChecker.scala (find-the-bug 5.5): datas_next = datas + io.axi.w.fire - (b_fire && datas =/= 0.U) — one response decrements exactly one outstanding write; the bug was decrementing on B valid without the fire/count guard, which corrupted the accounting under backpressure.
- Vga.scala: horizontal/vertical counters on pixel ticks; hsync/vsync windows; vblank_start = tick && lineEnd && v === VVisible-1 swaps front buffer when swap_pending; column = h >> 2, row = v >> 2, index = row * WordsPerLine + (column >> 3), pixel lane = column(2,0), 4-bit palette index; video outputs registered on tick.

Code: https://github.com/Suzu1Dev/ca2026-mycpu/blob/1eaedd7/5-soc/src/main/scala/mycpu/soc/

### Tests (make test)

~~~text
[info] Tests: succeeded 116, failed 0, canceled 0, ignored 0, pending 0
[info] All tests passed.
[success] Total time: 443 s
~~~

Device checks: make check-vga passed (vgatest and nyancat frames equal the golden frames; VGA_SHIFT=1 negative control differs as required). make check-qr FAILED in this run: qrcode-vga.elf exit code 2, style=classic ecc=M version=5 does not fit at scale 3 (cycles 2146889 instret 1149747), the run ended before it showed 6 frames. I did not diagnose it before the deadline; the xbar/master/slave/checker/vga specs in make test (116/116) and check-vga pass.

### Benchmark report, build/bench/t5.csv (make bench; rv32im_zicsr rows for Dhrystone and qrcode-table-M/H)

| variant | benchmark | cycles | instret | cpi | hpm_cycles | hpm_instret | hpm1 | hpm2 | hpm4 | hpm5 | hpm6 | hpm7 | hpm8 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stall | dhrystone | 588045 | 243020 | 2.420 | 588099 | 243041 | 0 | 43509 | 118000 | 87018 | 43509 | 96503 | 28 |
| Stall | qrcode-table-M | 1505529 | 637716 | 2.361 | 1505553 | 637732 | 92548 | 83770 | 390250 | 167540 | 83770 | 133679 | 34 |
| Stall | qrcode-table-H | 2448302 | 1023198 | 2.393 | 2448326 | 1023214 | 176936 | 134044 | 635155 | 268088 | 134044 | 210855 | 34 |
| Forward | dhrystone | 481545 | 243020 | 1.982 | 481599 | 243041 | 0 | 43509 | 11500 | 87018 | 43509 | 96503 | 28 |
| Forward | qrcode-table-M | 1158504 | 637716 | 1.817 | 1158528 | 637732 | 92548 | 83770 | 43225 | 167540 | 83770 | 133679 | 34 |
| Forward | qrcode-table-H | 1882096 | 1023198 | 1.839 | 1882120 | 1023214 | 176936 | 134044 | 68949 | 268088 | 134044 | 210855 | 34 |
| EarlyBranch | dhrystone | 441042 | 243020 | 1.815 | 441090 | 243041 | 0 | 43509 | 35000 | 23009 | 43509 | 96503 | 28 |
| EarlyBranch | qrcode-table-M | 1130118 | 637716 | 1.772 | 1130140 | 637732 | 92548 | 83770 | 106402 | 75975 | 83770 | 133679 | 34 |
| EarlyBranch | qrcode-table-H | 1842356 | 1023198 | 1.801 | 1842378 | 1023214 | 176936 | 134044 | 174400 | 122895 | 134044 | 210855 | 34 |

### Exercises 5.1 and 5.6 explained

- 5.1 (one response per transfer): the master keeps independent pending flags ar_wait, aw_wait and w_wait: when AW is accepted but W is not, W keeps its byte and strobe and the response is awaited on B, not R. resp error compares the two-bit selected response to Okay (not just bit 1), so SLVERR/DECERR are reported as errors. The checker keeps separate counters reads/addresses/datas and decrements on handshake (fire), never on valid alone: an example from the log is AW accepted at cycle x, W accepted later, B completed when BREADY is high; the counts are (1,0) -> (1,1) -> (0,0) only on the fire cycles.
- 5.6 (align the display and the pixel): h and v counters advance on tick; h_active/v_active, hsync/vsync and the framebuffer index all derive from the same h, v sample. At (639,479) with Scale=4 the scaled column = 639>>2 = 159, row = 479>>2 = 119, word = 119*20 + (159>>3) = 2,380 + 19 = 2,399, lane = 159 & 7 = 7 — the same arithmetic as the Vga index/column/lane expressions. A pending swap changes the front buffer at vblank_start and survives for the next frame if a new request arrives simultaneously. check-vga's golden frames and the VGA_SHIFT=1 negative control confirm the alignment.

### T5 Q1: the price of the bus (qrcode-table-M, Forward, and Stall)

Prediction (notes/t5-q1.md, from T4 qrcode-table-M Forward: hpm_cycles 941,079 with hpm_instret 637,732, hpm1 92,548, hpm4 43,225, hpm5 167,540, hpm8 34): the bus adds one I-side wait per redirect (hpm6 = hpm2 = 83,770) and one D-side wait per RAM data access (hpm7 = 133,679); predicted hpm_cycles = 941,079 + 83,770 + 133,679 = 1,158,528 and CPI 1.817. (I wrote 1,158,506 using cycles 941,057 instead of hpm_cycles 941,079; the 22 difference is just the marker-window offset.)

| Variant | T4 hpm_cycles | T5 hpm_cycles | T5 - T4 | T5 hpm6 | T5 hpm7 | T5 hpm4 | T5 CPI |
|---|---:|---:|---:|---:|---:|---:|---:|
| Forward | 941,079 | 1,158,528 | +217,449 | 83,770 | 133,679 | 43,225 | 1.817 |
| Stall | 1,292,174 | 1,505,553 | +213,379 | 83,770 | 133,679 | 390,250 (T4 394,320) | 2.361 |

Forward: the difference is exactly hpm6 + hpm7 = 83,770 + 133,679 = 217,449; hpm1, hpm4, hpm5 and hpm8 are identical to T4. Stall: the same +83,770 +133,679, but hpm4 falls by 4,070 (394,320 -> 390,250), so the total rise is 213,379: under bus latency some load-use bubbles in the Stall variant turn into D-side waits/re-timed hazards. The measured Forward result 1,158,528 matches the prediction exactly once the marker offset is used.

### T5 Q2: wait states (RAM_WAIT = 1, qrcode-table-M)

Prediction (notes/t5-q2.md): every RAM response gains one wait state; I predicted hpm7 doubles to 267,358, hpm6 doubles from 83,770 to 167,540 (only redirect refills) and cycles = 1,375,953, CPI 2.158.

Measurement: make bench-one VARIANT=Forward RAM_WAIT=1 BENCH_OUT=../build/q2.csv:

| Counter | default Forward | RAM_WAIT=1 Forward | change |
|---|---:|---:|---:|
| cycles | 1,158,504 | 1,740,512 | +582,008 |
| instret | 637,716 | 637,716 | 0 |
| CPI | 1.817 | 2.729 | +0.912 |
| hpm_cycles | 1,158,528 | 1,740,539 | +582,011 |
| hpm_instret | 637,732 | 637,732 | 0 |
| hpm1 divider busy | 92,548 | 92,548 | 0 |
| hpm4 load-use | 43,225 | 43,225 | 0 |
| hpm5 flush | 167,540 | 167,540 | 0 |
| hpm6 I-side wait | 83,770 | 532,105 | +448,335 |
| hpm7 D-side wait | 133,679 | 267,358 | +133,679 |
| hpm8 other | 34 | 31 | -3 |

hpm7 matches the prediction exactly (2 x 133,679 = 267,358). hpm6 is much larger than predicted (532,105 vs 167,540): RAM_WAIT adds a wait cycle to every RAM response, including every instruction fetch, not only the refill after a redirect. With the extra cycle the straight-line fetch latency no longer fits the fetch window, so ordinary fetches stall too and hpm6 counts 448,335 extra bubbles beyond the redirect refills. The identity holds: 637,732 + 92,548 + 43,225 + 167,540 + 532,105 + 267,358 + 31 = 1,740,539. In a waveform one fetch and one load with RAM_WAIT=1 show one more cycle between AR and R and between AW/W and B than with RAM_WAIT=0 (AR/R and AW/W/B channels are the Axi4LiteRam wait-state counter, RAM_WAIT wait states added to every response).

### T5 Q3: a device access (VGA palette entry vs RAM)

Program: experiments/programs/t5store/main.c: bench_palette(n) stores n words to VGA_PALETTE + 4*(i&15) (0x20000040..) around csrr mcycle reads; bench_ram(n) stores to a RAM array the same way; n = 8 and n = 40. Command: make sim VARIANT=Forward ELF=../build/sw/mycpu/rv32im_zicsr/t5store.elf SIM_ARGS=+retire-log=....

| Loop | n=8 cycles | n=40 cycles | slope (40-8)/32 |
|---|---:|---:|---:|
| palette entry (VGA) | 93 | 445 | 352/32 = 11.0 cycles/store |
| RAM | 76 | 364 | 288/32 = 9.0 cycles/store |

The 6-instruction loop (andi, add, slli, sw, addi, bne) costs 6 cycles plus bubbles: the retire log shows idle 2 cycles before the palette sw retires (cycles 613-614 for the sw at 615 in the first palette iteration) vs idle 1 before the RAM sw (cycle 1186 for the sw at 1187), and idle 3 after the taken bne in both (2 flush bubbles + 1 I-side fetch bubble). So the palette store costs 2 wait cycles and the RAM store 1 wait cycle; 11 vs 9 per iteration. The palette store goes through the crossbar to the VGA's MemPortSlave, which registers the B response (Queue entries=1 and b_valid register), so the master sees BVALID one cycle after the device accepts; the RAM's Axi4LiteSlave answers B one cycle after AW/W. In a device store cycle: the master raises AWVALID and WVALID, the crossbar's aw_hit/w_hit one-hot select routes them to the VGA slave and AWREADY/WREADY are high when it accepts; the MemPortSlave then presents the request to the VGA device (req.valid and req.ready high in the accept cycle), and in the following cycle BVALID and BREADY are high together so the store retires (the retire record appears after the 2 idle cycles).

## BONUS contribution (item 9: improve CodeTrial)

I opened pull request #1218 to sysprog21/codetrial, "Run the script suites on macOS when needed" (https://github.com/sysprog21/codetrial/pull/1218, opened 2026-12-26, branch ci/macos-script-suites, +200/-11 across 4 files, 3 commits: 69d02a2, 65d468a, 1c39c63, labels area: ci / area: docs). It closes issue #934 (https://github.com/sysprog21/codetrial/issues/934), which reports that the three affected script test suites never ran on macOS in CI, so Ubuntu did not see failures that only reproduce on macOS.

What the change does:

- .github/workflows/check.yml: a plan job compares the checked-out tree with the event base on pull requests, merge groups and pushes to main; changes to scripts/**, the three affected test files or the workflow itself schedule the three script suites on macos-15. Unrelated changes do not start a macOS runner.
- The required check accepts only success/true or skipped/false for the macOS result paired with a successful plan output; missing output or a failed detection blocks the check. The Windows block from #1195 stays independent, and both blocks were tested together locally.
- The macOS budget tests install locked Node dependencies without downloading Chromium and run the join-permit suite with one worker so its 0.7 s deadline is not starved (65d468a, 1c39c63).
- docs/development.md and the workflow tests (tests/test_check_workflow.py, tests/test_test_gate.py) are updated with the new gating rules.

Validation recorded in the PR: actionlint passes; python3 scripts/run-python-tests.py tests/test_check_workflow.py tests/test_test_gate.py ran 104 tests (1 skipped) in 10 s; 109 tests with the Windows changes reconciled; 375 combinations of Windows, macOS and plan results exercised, and only a successful Windows job plus a successful plan paired with either allowed macOS outcome passed. On hosted macos-15, the first run passed all 19 fetch-gate-note tests (13 of 138 run-budget tests failed because worker fixtures needed Playwright), after npm ci 137 of 138 run-budget tests passed, and the third run was still cancelled before starting; the five Ubuntu gate jobs passed on the latest revision while the separate audit job failed downloading cargo-audit with HTTP 403. The PR is open and currently a draft, waiting for a rerun to verify all three suites.

No pull request was opened for MyCPU itself (item 10): I did not have a non-answer improvement to upstream ca2026-mycpu to submit.

## Closing: what passed and what did not

- make test: T1 60/60, T2 70/70, T3 141/141, T4 44/44, T5 116/116.
- make -C 1-single-cycle quiz: 100.0/100; make quiz-score: 100.0 on all six T4/T5 variants.
- check-deps passes; make history 49 commits continue the Change-Id chain; review note recorded on 1eaedd7; CI (history, hook tools, review) green on 1eaedd7.
- Failing or not repeated checks: T5 make check-qr failed as described above; ACT4 runs (T3-T5) and full cosim-programs/test-riscv-tests for every T4/T5 variant were not repeated because of the deadline; T1/T2/T3 test-riscv-tests, T1 mutant sra, T2 mutant no-sign-fix, check-uart for T1-T4 and check-vga passed as listed in the sections.
