#!/bin/bash
# Assemble every kernel .txt into a memory image .x, using the real RISC-V
# toolchain rather than a hand-written assembler.
#
#   ./code/benchmarks/build_kernels.sh [file.txt ...]
#
# The image format is one 32-bit word per line, little-endian, which is what
# main_memory.sv reads with $readmemh. The link address is BASE_ADDR, so word 0
# is the first instruction.
#
# Needs riscv64-elf-as/ld/objcopy:  brew install riscv64-elf-gcc
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
LD_SCRIPT="$DIR/link.ld"
hexify() {  # $1 = binary file, $2 = output .x
    python3 - "$1" "$2" <<'PY'
import struct, sys
data = open(sys.argv[1], "rb").read()
if len(data) % 4:
    sys.exit(f"{sys.argv[1]}: size {len(data)} is not a whole number of words")
with open(sys.argv[2], "w") as out:
    for i in range(0, len(data), 4):
        out.write(f"{struct.unpack('<I', data[i:i+4])[0]:08x}\n")
PY
}

for tool in riscv64-elf-as riscv64-elf-ld riscv64-elf-objcopy; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "missing $tool -- install the toolchain first: brew install riscv64-elf-gcc" >&2
        exit 2
    }
done

files=("$@")
[ ${#files[@]} -eq 0 ] && files=("$DIR"/*.txt)

for src in "${files[@]}"; do
    stem="${src%.txt}"
    riscv64-elf-as -march=rv32i -mabi=ilp32 -o "$stem.o" "$src"
    riscv64-elf-ld -m elf32lriscv -T "$LD_SCRIPT" -o "$stem.elf" "$stem.o"
    riscv64-elf-objcopy -O binary "$stem.elf" "$stem.bin"
    hexify "$stem.bin" "$stem.x"
    rm -f "$stem.o" "$stem.elf" "$stem.bin"
    echo "wrote $(basename "$stem").x ($(wc -l < "$stem.x" | tr -d ' ') words)"
done
