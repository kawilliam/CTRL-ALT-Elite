#!/bin/bash
# What is installed, and what each missing tool disables. Run this first on a
# fresh clone: every number this project reports comes from one of these tools.
set +e
ok()   { printf "  \033[32m%-10s\033[0m %s\n" "$1" "$2"; }
miss() { printf "  \033[31m%-10s\033[0m %s\n" "$1" "$2"; }

have_verilator=$(command -v verilator)
have_python=$(command -v python3)
have_yosys=$(command -v yosys)
have_riscv=$(command -v riscv64-elf-as)
have_docker=$(command -v docker)
have_sta=$(command -v sta)

echo "Tool check"
[ -n "$have_python" ]     && ok python3 "$(python3 -V 2>&1)" || miss python3 "install Python 3"
[ -n "$have_verilator" ]  && ok verilator "$(verilator --version 2>/dev/null | head -1)" || miss verilator "brew install verilator  (needed for every test and cycle count)"
[ -n "$have_yosys" ]      && ok yosys "$(yosys -V 2>/dev/null | head -1)" || miss yosys "brew install yosys  (needed for area)"
[ -n "$have_riscv" ]      && ok riscv-toolchain "$(riscv64-elf-as --version 2>/dev/null | head -1)" || miss riscv-toolchain "brew install riscv64-elf-gcc  (needed to rebuild kernels)"
if [ -n "$have_docker" ]; then
    if docker image inspect openroad/opensta:latest >/dev/null 2>&1; then
        ok docker "openroad/opensta present (needed for fmax)"
    else
        miss docker-image "docker pull --platform linux/amd64 openroad/opensta  (needed for fmax)"
    fi
else
    miss docker "Docker Desktop  (needed for fmax; not required for anything else)"
fi
[ -n "$have_sta" ] && ok sta "system OpenSTA -- used automatically when present"

echo
echo "What you can do:"
[ -n "$have_verilator" ] && echo "  make test      run the 69-test suite"
[ -n "$have_verilator" ] && echo "  make measure   suite + cycles/CPI/overhead per suite"
[ -n "$have_yosys" ]     && echo "  make synth STAGE=6   area (and fmax if docker is set up)"
[ -n "$have_yosys" ]     && echo "  make stages STAGES='4 5 6'   the whole ladder in one table"
[ -n "$have_riscv" ] && echo "  make bench-build     reassemble the kernel images"
echo "  make tools     this message"
command -v verilator >/dev/null 2>&1 && command -v yosys >/dev/null 2>&1 || \
    echo "  make install   installs what is missing (brew formula(s), OpenSTA image)"
