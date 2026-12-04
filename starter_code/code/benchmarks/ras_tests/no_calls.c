/* Worst case for the RAS: a loop with no calls at all. Nothing to push,
 * nothing to pop. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    ft_n = 30;
    volatile int acc = 0;
    for (int i = 0; i < ft_n; i++)
        acc++;
    report(acc == 30);
}
