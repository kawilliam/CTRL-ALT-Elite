/* A branch per iteration whose direction follows a hash of the counter.
 *
 * The LSB pattern of a multiplicative hash is not periodic at the loop length,
 * so a 2-bit counter in the BHT cannot lock on: this is the branch-density case
 * that shows what decode-time resolution costs when prediction is wrong, and
 * what it saves when resolution lands in D.
 *
 * The same expression is evaluated a second time without a branch, so the sums
 * must agree.
 */
#include "feature_test.h"

static int branched(int n)
{
    int a = 0;
    for (int i = 0; i < n; i++) {
        unsigned x = (unsigned)i * 2654435761u;
        if (x & 0x10000u) {
            a += i;
        } else {
            a -= 1;
        }
    }
    return a;
}

static int branchless(int n)
{
    int a = 0;
    for (int i = 0; i < n; i++) {
        unsigned x = (unsigned)i * 2654435761u;
        a += (int)((x >> 16) & 1u) * (i + 1) - 1;
    }
    return a;
}

FT_MAIN int main(void)
{
    ft_n = 320;
    report(branched(ft_n) == branchless(ft_n));
}
