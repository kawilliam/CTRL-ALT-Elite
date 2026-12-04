/* Branch feature, best case: a single back-edge taken 39 times and not taken
 * once. The predictor learns it; only entry and exit mispredict. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    ft_n = 40;
    volatile int acc = 0;
    for (int i = 0; i < ft_n; i++)
        acc++;
    report(acc == 40);
}
