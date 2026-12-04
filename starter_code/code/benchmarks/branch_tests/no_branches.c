/* Worst case for every branch feature: straight-line arithmetic, nothing to predict. */
#include "feature_test.h"
FT_MAIN int main(void)
{
    volatile int a = 0;
    a += 1; a += 1; a += 1; a += 1; a += 1; a += 1;
    a += 1; a += 1; a += 1; a += 1; a += 1; a += 1;
    report(a == 12);
}
