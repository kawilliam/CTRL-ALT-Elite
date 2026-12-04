/* RAS, nesting with a shared callee: `sub` is called from the loop and from
 * inside `outer`, so its single return instruction has two destinations.
 * Plain nesting would not show this -- with one target per return the BTB is
 * enough. */
#include "feature_test.h"
static volatile int bias = 4;
__attribute__((noinline)) static int sub(void) { return bias; }
__attribute__((noinline)) static int outer(void) { return sub(); }
FT_MAIN int main(void)
{
    volatile int acc = 0;
    ft_n = 15;
    for (int i = 0; i < ft_n; i++) {
        if (i & 1)
            acc += outer();
        else
            acc += sub();
    }
    report(acc == 60);
}
