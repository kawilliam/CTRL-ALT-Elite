# One entry point for the measurements. Each target is a thin wrapper: the real
# work lives in verif/, synthesis/ and code/benchmarks/.
#
#   make tools                 what is installed, and what each tool enables
#   make install               install what is missing (brew + docker image)
#   make test                  the 69-test suite
#   make stats                 cycles, CPI and the static census
#   make measure               suite + cycles, CPI, overhead, geomean per suite
#   make synth                 area
#   make everything            test + measure + ladder with synthesis


.PHONY: tools install test measure stats synth everything clean

tools:
	@bash scripts/tools.sh

install:
	@bash scripts/tools.sh --install

test:
	@make -s sim-all -C verif/

stats:
	@python3 scripts/stats.py all

measure: test
	@python3 scripts/compare_suites.py

synth:
	@bash scripts/synth_local.sh


everything: test measure
	@python3 scripts/stats.py all

clean:
	@rm -rf verif/obj_dir_* verif/Sim verif/_results.txt synth.v synth.json synth_nomem.v
	@echo "cleaned build outputs (synthesis/fmax.csv kept)"
