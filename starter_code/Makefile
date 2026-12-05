# One entry point for the measurements. Each target is a thin wrapper: the real
# work lives in verif/, synthesis/ and code/benchmarks/.
#
#   make tools                 what is installed, and what each tool enables
#   make install               install what is missing (brew + docker image)
#   make test                  the 69-test suite
#   make feature FEATURE=fusion one feature, measured on the two rungs it spans
#   make stats                 every statistic, in one report
#   make measure               suite + cycles, CPI, overhead, geomean per suite
#   make synth STAGE=4         area (and fmax when docker is available)
#   make stages STAGES=4,5,6   the whole ladder: cycles and area/fmax per stage
#   make everything            test + measure + ladder with synthesis

STAGE  ?= 6
STAGES ?= 0 1 2 3 4 5 6

.PHONY: tools install test measure stats feature synth stages everything clean

tools:
	@bash scripts/tools.sh

install:
	@bash scripts/tools.sh --install

test:
	@make -s sim-all -C verif/

feature:
	@python3 scripts/feature.py $(FEATURE)

stats:
	@python3 scripts/stats.py all

measure: test
	@python3 scripts/compare_suites.py

synth:
	@bash scripts/synth_local.sh $(STAGE)

stages:
	@python3 scripts/stage_sweep.py --stages $(STAGES) --synth

everything: test measure
	@python3 scripts/stage_sweep.py --stages $(STAGES) --synth --suite instructor

clean:
	@rm -rf verif/obj_dir_* verif/Sim verif/_results.txt synth.v synth.json synth_nomem.v
	@echo "cleaned build outputs (synthesis/fmax.csv kept)"
