/* Fusion, v2 shape: the counter is the branch's second operand. */
#include "feature_test.h"
static volatile int seed = 1;   /* a load per iteration, so -O2 keeps the loop */
static volatile int result;

FT_MAIN int main(void)
{
    ft_n = 40;
    int limit = ft_n;
    int acc = 0;
    for (int i = limit, n = 0; n < i; i--, n++)
        acc += seed;   /* the branch tests the counter in rs2 */
    result = acc;
    report(result == 20);
}
