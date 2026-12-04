/* Several conditional branches per iteration, all predictable. This exercises
 * the predictor's table rather than its ability to follow one loop. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    ft_n = 30;
    volatile int acc = 0;
    for (int i = ft_n; i != 0; i--) {
        if (1) acc++;
        if (1) acc++;
        if (0) acc += 100;
        acc++;
    }
    report(acc == 90);
}
