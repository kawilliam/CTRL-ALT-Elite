/* Recursive divide and conquer
 */
#include "feature_test.h"

static int a[64];

static __attribute__((noinline)) int tree_sum(int lo, int hi)
{
    if (hi - lo == 1)
        return a[lo];

    int mid = (lo + hi) >> 1;
    int left = tree_sum(lo, mid);
    int right = tree_sum(mid, hi);
    __asm__ volatile("" : "+r"(right));
    return left + right;
}

FT_MAIN int main(void)
{
    ft_n = 64;
    int n = ft_n;

    int expect = 0;
    for (int i = 0; i < n; i++) {
        a[i] = i;
        expect += i;
    }

    report(tree_sum(0, n) == expect);
}
