/* Branch: one back-edge, taken 39 times then not taken once. A predictor should win. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    ft_n = 40;
    volatile int acc = 0;
    for (int i = 0; i < ft_n; i++)
        acc++;
    report(acc == 40);
}
