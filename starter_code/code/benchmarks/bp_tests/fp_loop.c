/* One indirect call in a loop, always to the same function
 */
#include "feature_test.h"

static int inc(int x) { return x + 1; }

static int (*volatile fp)(int) = inc;

FT_MAIN int main(void)
{
    ft_n = 128;
    int n = ft_n;
    int (*f)(int) = fp;

    int acc = 0;
    for (int i = 0; i < n; i++)
        acc = f(acc);

    report(acc == n);
}
