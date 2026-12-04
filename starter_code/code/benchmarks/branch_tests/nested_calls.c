/* RAS: sub is called from the loop and through outer, so its return has two targets.
 * Nesting with one target per return would not defeat the BTB. */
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
