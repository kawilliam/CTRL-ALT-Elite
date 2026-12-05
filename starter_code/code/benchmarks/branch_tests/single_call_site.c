/* RAS: 20 calls from one site. The BTB already predicts that return, so this is the
 * case the stack cannot improve. */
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
