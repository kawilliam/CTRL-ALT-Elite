# Tests for decode-time resolution and load-use forwarding

Five programs, one per hazard path this core adds over the version on `main`.
Each computes its result two ways and reports whether they agree, so a test
fails if either path returns a wrong value — not just a slow one.

| program | what it exercises | cycles | stalls | decode squashes |
|---|---|---|---|---|
| `jalr_call_chain.c` | 240 indirect calls through a volatile function table: one `jalr` per iteration, target changes every time | 5,383 | 1 | 430 |
| `branch_mix.c` | a branch per iteration whose direction follows a multiplicative hash, so a 2-bit BHT cannot lock on | 4,749 | 1 | 240 |
| `load_use_chain.c` | every load feeds the next load's address; walks a 64-cycle over 64 words | 1,317 | 0 | 9 |
| `pointer_chase.c` | the same dependency through a linked structure, three laps over 48 nodes | 1,469 | 0 | 7 |
| `straight_line.c` | control: arithmetic in a tight loop, no loads, one branch | 3,233 | 1 | 7 |

## Reading the numbers

`stalls` is the interesting column for the last three. A dependent load chain is
the case bare bypassing cannot cover: the value is not available in X, so without
the load-use path each step costs a bubble. Both chain tests report **zero
stalls**, which is the feature working rather than an absence of work.

`decode squashes` is not the harness's original `squashes` counter, which only
counts the execute-stage redirect. That counter read zero for every program here,
because this core resolves branches and `jalr` in decode and discards the fetched
instruction through `flush_d` instead. `verif/top_tb.sv` now counts those
separately, which is why `jalr_call_chain` shows 430 on 240 calls: every call and
return throws away the instruction fetched behind it. Resolution in decode
shortens the penalty; it does not remove it.

`straight_line.c` exists to fail in a specific way: nothing in it can benefit from
either feature, so its cycle count should not move. If it does, the change is
costing something outside its target.

## Building one

The `.x` images are committed, so running the suite needs nothing built. To
regenerate an image from source:

```bash
riscv64-elf-gcc -march=rv32i -mabi=ilp32 -O2 -nostdlib -nostartfiles \
  -ffreestanding -I code/benchmarks -T code/benchmarks/link.ld \
  -o name.elf name.c
riscv64-elf-objcopy -O binary name.elf name.bin
python3 -c "import struct;d=open('name.bin','rb').read();d+=b'\0'*(-len(d)%4);\
open('name.x','w').write(''.join('%08x\n'%struct.unpack('<I',d[i:i+4])[0] for i in range(0,len(d),4)))"
```

`-nostdlib` matters: RV32I has no multiply or divide, so any `*`, `/` or `%` on
values the compiler cannot fold pulls in `__mulsi3` or `__modsi3` from libgcc and
the link fails. Two of these programs were rewritten to avoid that, which is why
`load_use_chain` steps by `13i + 1 mod 64` rather than multiplying indices.
