#!/bin/bash
# Install what the measurement scripts need. Only what is missing, one command
# at a time, printed before it runs, and never with sudo: anything that needs
# admin rights is reported so you can decide.
#
#   make install
set -u

say()  { printf "\n== %s\n" "$1"; }
run()  { echo "   $*"; "$@"; }

if [ "$(uname)" = "Darwin" ]; then
    say "macOS: Homebrew"
    if ! command -v brew >/dev/null 2>&1; then
        echo "   Homebrew is missing. Install it first:"
        echo "     /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
        exit 1
    fi
    echo "   brew $(brew --version 2>/dev/null | head -1 | awk '{print $2}')"

    for formula in verilator yosys riscv64-elf-gcc; do
        say "$formula (needed for: $([ "$formula" = verilator ] && echo 'tests and cycle counts' || echo 'area'))"
        if command -v "$formula" >/dev/null 2>&1; then
            echo "   already installed: $(command -v "$formula")"
        else
            run brew install "$formula"
        fi
    done

    say "openroad/opensta image (needed for: fmax)"
    if ! command -v docker >/dev/null 2>&1; then
        echo "   Docker is missing, and it cannot be installed without admin rights."
        echo "   Install Docker Desktop from https://www.docker.com/products/docker-desktop/"
        echo "   then re-run 'make install'. Area and the test suite work without it."
    elif docker image inspect openroad/opensta:latest >/dev/null 2>&1; then
        echo "   already present"
    else
        run docker pull --platform linux/amd64 openroad/opensta:latest
    fi
else
    say "Linux"
    echo "   Verilator: install with your package manager (apt/dnf)."
    echo "   Yosys + OpenSTA: the course flow provides them through librelane's"
    echo "   nix-shell on an EA machine; 'make tools' shows what is visible here."
    echo "   Everything except area and fmax runs with verilator alone."
fi

say "done: run 'make tools' to see what is now available"
