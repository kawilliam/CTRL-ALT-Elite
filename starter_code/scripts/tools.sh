#!/bin/bash
# What the measurement scripts need: report what is installed, or install what
# is missing.
#
#   scripts/tools.sh            report (what each missing tool disables)
#   scripts/tools.sh --install  install anything missing
#
# Nothing here uses sudo: anything that needs admin rights is reported with the
# command to run instead.
set -u

install=0
[ "${1:-}" = "--install" ] && install=1
say() { printf "\n== %s\n" "$1"; }
run() { echo "   $*"; "$@"; }

if [ "$install" = "1" ]; then
    if [ "$(uname)" = "Darwin" ]; then
        say "macOS: Homebrew"
        if ! command -v brew >/dev/null 2>&1; then
            echo "   Homebrew is missing. Install it first:"
            echo "     /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
            exit 1
        fi
        for formula in verilator yosys riscv64-elf-gcc; do
            case "$formula" in
                verilator)        why="tests and cycle counts" ;;
                yosys)            why="area" ;;
                riscv64-elf-gcc)  why="rebuilding kernel images" ;;
            esac
            say "$formula (needed for: $why)"
            if command -v "$formula" >/dev/null 2>&1; then
                echo "   already installed"
            else
                run brew install "$formula" || exit 1
            fi
        done
        say "openroad/opensta image (needed for: fmax)"
        if ! command -v docker >/dev/null 2>&1; then
            echo "   Docker is missing and cannot be installed without admin rights."
            echo "   Get Docker Desktop from https://www.docker.com/products/docker-desktop/"
        elif docker image inspect openroad/opensta:latest >/dev/null 2>&1; then
            echo "   already present"
        else
            run docker pull --platform linux/amd64 openroad/opensta:latest
        fi
    else
        say "Linux"
        echo "   Verilator and riscv64-elf-gcc come from your package manager."
        echo "   Yosys + OpenSTA come from librelane's nix-shell on an EA machine."
        echo "   Everything except area and fmax runs with verilator alone."
    fi
fi

# ---- report ----
ok()   { printf "  \033[32m%-16s\033[0m %s\n" "$1" "$2"; }
miss() { printf "  \033[31m%-16s\033[0m %s\n" "$1" "$2"; }
have_python=$(command -v python3); have_verilator=$(command -v verilator)
have_yosys=$(command -v yosys); have_riscv=$(command -v riscv64-elf-as)
have_docker=$(command -v docker); have_sta=$(command -v sta)

echo "Tool check"
[ -n "$have_python" ]    && ok python3 "$(python3 -V 2>&1)" || miss python3 "install Python 3"
[ -n "$have_verilator" ] && ok verilator "$(verilator --version 2>/dev/null | head -1)" || miss verilator "brew install verilator  (tests and cycle counts)"
[ -n "$have_yosys" ]     && ok yosys "$(yosys -V 2>/dev/null | head -1)" || miss yosys "brew install yosys  (area)"
[ -n "$have_riscv" ]     && ok riscv-toolchain "$(riscv64-elf-as --version 2>/dev/null | head -1)" || miss riscv-toolchain "brew install riscv64-elf-gcc  (rebuild kernels)"
if [ -n "$have_docker" ]; then
    if docker image inspect openroad/opensta:latest >/dev/null 2>&1; then
        ok opensta-image "present (fmax)"
    else
        miss opensta-image "docker pull --platform linux/amd64 openroad/opensta  (fmax)"
    fi
else
    miss docker "Docker Desktop (fmax only)"
fi
[ -n "$have_sta" ] && ok sta "system OpenSTA -- used automatically when present"

echo
echo "What you can do:"
[ -n "$have_verilator" ] && echo "  make test            the 69-test suite"
[ -n "$have_verilator" ] && echo "  make stats           every statistic in one report"
echo "  make measure         cycles, CPI, overhead per suite"
[ -n "$have_riscv" ]     && echo "  make bench-build     reassemble the kernel images"
[ -n "$have_yosys" ]     && echo "  make synth STAGE=6   area (and fmax with docker)"
[ -n "$have_yosys" ]     && echo "  make stages          the ladder in one table"
echo "  make install         install anything missing"
