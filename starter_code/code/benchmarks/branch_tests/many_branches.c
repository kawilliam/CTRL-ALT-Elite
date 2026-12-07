/* Branch: four conditional branches per iteration, all predictable. Exercises the
 * table rather than one loop. */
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
