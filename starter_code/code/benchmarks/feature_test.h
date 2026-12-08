/* Shared epilogue for the feature tests.
 *
 * The harness decides pass/fail from x1, and stops the simulation when it sees
 * `ecall`. Each test computes a result, compares it, then calls:
 *
 *     report(ok);      // sets x1 = 1 on success, 0 otherwise, then ecall
 *
 * Declared static inline so it inlines without a libc or a stack frame. */
#ifndef FEATURE_TEST_H
#define FEATURE_TEST_H

/* The harness starts at BASE_ADDR, so main must be the first thing in .text.
 * Helper functions go after it. */
#define FT_MAIN __attribute__((section(".text.main")))

/* Trip count, written then read through a volatile so -O2 cannot fold the
 * loop into a constant. One per translation unit. */
static volatile int ft_n;

static inline void report(int ok)
{
    __asm__ volatile("addi x1, x0, 0" ::: "x1");
    if (ok)
        __asm__ volatile("addi x1, x0, 1" ::: "x1");
    __asm__ volatile("ecall");
    for (;;)
        ;
}

#endif
