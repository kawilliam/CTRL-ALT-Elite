#!/bin/bash
# Build every benchmark into a memory image .x with the real RISC-V toolchain:
#   *.txt  assembled with riscv64-elf-as
#   *.c    compiled with riscv64-elf-gcc -O2, freestanding, entry = main
#
#   ./scripts/build_kernels.sh [file.txt ...]
#
# The image format is one 32-bit word per line, little-endian, which is what
# main_memory.sv reads with $readmemh. The link address is BASE_ADDR, so word 0
# is the first instruction.
#
# Needs riscv64-elf-as/ld/objcopy:  brew install riscv64-elf-gcc
set -e
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
DIR="$(cd "$SCRIPTS/../code/benchmarks" && pwd)"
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
if [ ${#files[@]} -eq 0 ]; then
    # Our own tests only. grader_tests/*.c are the instructor's sources, shipped
    # without the header they were compiled with; their images come with the set
    # and must not be rebuilt here.
    files=("$DIR"/*.txt)
    for sub in branch_tests macro_op_tests ras_tests; do
        files+=("$DIR/$sub"/*.txt "$DIR/$sub"/*.c)
    done
fi

for src in "${files[@]}"; do
    [ -f "$src" ] || continue
    stem="${src%.*}"
    case "$src" in
        *.c)
            riscv64-elf-gcc -march=rv32i -mabi=ilp32 -O2 -ffreestanding \
                -nostdlib -nostartfiles -fno-builtin \
                -I"$(dirname "$src")" -I"$DIR" \
                -T "$LD_SCRIPT" -e main -Wl,--build-id=none \
                -o "$stem.elf" "$src"
            ;;
        *.txt)
            riscv64-elf-as -march=rv32i -mabi=ilp32 -o "$stem.o" "$src"
            riscv64-elf-ld -m elf32lriscv -T "$LD_SCRIPT" -o "$stem.elf" "$stem.o"
            ;;
    esac
    riscv64-elf-objcopy -O binary "$stem.elf" "$stem.bin"
    hexify "$stem.bin" "$stem.x"
    rm -f "$stem.o" "$stem.bin"
    printf "%-28s %4s words\n" "$(basename "$stem").x" "$(wc -l < "$stem.x" | tr -d ' ')"
done
