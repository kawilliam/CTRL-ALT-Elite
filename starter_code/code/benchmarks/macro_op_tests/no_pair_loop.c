/* Fusion, worst case: written so no addi sits next to a branch. Whether one ends up
 * there is the compiler's decision -- see the README. */
#include "feature_test.h"
static volatile int seed = 1;   /* a load per iteration, so -O2 keeps the loop */
static volatile int result;

FT_MAIN int main(void)
{
    ft_n = 40;
    int limit = ft_n;
    int acc = 0;
    int i = limit;
    while (i) {            /* decrement first, so the branch is preceded by an add */
        i = i - 1;
        acc += seed;
        acc += seed;
    }
    result = acc;
    report(result == 80);
}
