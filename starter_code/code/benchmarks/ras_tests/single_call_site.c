/* RAS, modest case: twenty calls from one site. The BTB predicts that return
 * already, so the stack adds little. */
#include "feature_test.h"
static volatile int bias = 5;   /* keeps the callee out of the constant folder */
__attribute__((noinline)) static int sub(void) { return bias; }
FT_MAIN int main(void)
{
    volatile int acc = 0;
    ft_n = 20;
    for (int i = 0; i < ft_n; i++)
        acc += sub();
    report(acc == 100);
}
