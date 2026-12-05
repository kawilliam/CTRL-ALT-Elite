/* Fusion, v1 shape: counter decremented by addi, loop branch tests that register. */
#include "feature_test.h"
static volatile int seed = 1;   /* a load per iteration, so -O2 keeps the loop */
static volatile int result;

FT_MAIN int main(void)
{
    ft_n = 40;
    int limit = ft_n;
    int acc = 0;
    for (int i = limit; i != 0; i--)
        acc += seed;   /* register work: no store between the addi and the branch */
    result = acc;
    report(result == 40);
}
