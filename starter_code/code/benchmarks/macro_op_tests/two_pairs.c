/* Fusion: two counted loops back to back, so the pair appears twice per pass. */
#include "feature_test.h"
static volatile int seed = 1;   /* a load per iteration, so -O2 keeps the loop */
static volatile int result;

FT_MAIN int main(void)
{
    ft_n = 20;
    int limit = ft_n;
    int acc = 0;
    for (int i = limit; i != 0; i--)
        acc += seed;
    for (int j = limit; j != 0; j--)
        acc += seed;
    result = acc;
    report(result == 40);
}
