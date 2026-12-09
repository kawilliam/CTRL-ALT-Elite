/* Nested loops
 */
#include "feature_test.h"

FT_MAIN int main(void)
{
    ft_n = 16;
    int n = ft_n;

    int sum = 0;
    for (int i = 0; i < n; i++)
        for (int j = 0; j < n; j++)
            sum += i ^ j;

    report(sum == 1920);
}
