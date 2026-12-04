/* RAS, strong case: one callee reached from two different callers.
 *
 * `sub` has a single return instruction, but it is called from via_a and from
 * via_b, so that instruction's target alternates between two addresses. A BTB
 * keyed on the return's own PC stores one target and predicts neither; a stack
 * keeps both.
 *
 * (Written this way because two calls in one loop get merged by gcc: same
 * callee, same arguments, one `jal` at the end. Calling through different
 * callers cannot be merged.)
 */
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
