/* RAS: one callee reached from two callers, so its single return instruction has two
 * targets and a BTB predicts neither. (Two calls in one loop get merged by gcc.) */
#include "feature_test.h"
static volatile int bias = 5;
__attribute__((noinline)) static int sub(void) { return bias; }
__attribute__((noinline)) static int via_a(void) { return sub() + 1; }
__attribute__((noinline)) static int via_b(void) { return sub() + 2; }

FT_MAIN int main(void)
{
    volatile int acc = 0;
    ft_n = 20;
    for (int i = 0; i < ft_n; i++) {
        if (i & 1)
            acc += via_a();
        else
            acc += via_b();
    }
    report(acc == 130);
}
