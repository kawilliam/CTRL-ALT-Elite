/* Branch feature, worst case for direction prediction: the branch changes
 * direction every iteration, so a 2-bit counter never settles. This is where
 * a cheaper mispredict (decode instead of execute) is worth the most. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    ft_n = 40;
    volatile int acc = 0;
    for (int i = ft_n; i != 0; i--) {
        if (i & 1)
            acc++;
        else
            acc++;
    }
    report(acc == 40);
}
