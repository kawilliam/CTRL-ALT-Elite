# The demo path: build the core, run the tests, run one program.
#
#   make test                                   the 75-test suite
#   make run -C verif/ TEST_DIR=benchmarks/grader_tests TEST=Fibonacci
#   make tb-ras_tb -C verif/                    one unit testbench
#   make clean                                  remove build outputs
#
# Synthesis and analysis are not part of this repository; the numbers they
# produced are in the project report.
.PHONY: test clean

test:
	@make -s sim-all -C verif/

clean:
	@rm -rf verif/obj_dir_* verif/Sim verif/_results.txt
	@echo "cleaned build outputs"
