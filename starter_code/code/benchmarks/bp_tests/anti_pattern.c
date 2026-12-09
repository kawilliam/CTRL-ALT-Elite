/* Alternating branch: the BHT gets no gain on it.
 */
#include "feature_test.h"

static volatile int flag;
static volatile int sink;

FT_MAIN int main(void)
{
    ft_n = 128;
    int n = ft_n;

    int count = 0;
    for (int i = 0; i < n; i++) {
        if (flag) { count++; sink = i; }
        flag = !flag;           /* T, NT, T, NT, ... */
    }

    report(count == n / 2);
}
