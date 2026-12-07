/* Every load feeds the address of the next one.
 *
 * arr is filled so that summing it directly is a known quantity. The second
 * loop walks a single 64-cycle over the same indices -- idx[i] = (13i + 1) mod
 * 64, which is one cycle because 13 = 1 mod 4 and the offset is odd -- so it
 * touches every element exactly once, but each iteration's load address depends
 * on the previous load's value.
 *
 * That dependency is what bare bypassing cannot cover: the load result is not
 * available in X, so without the load-use path and the narrow interlock each
 * step costs a bubble. The test checks the walk's sum equals the direct sum.
 */
#include "feature_test.h"

#define N 64

static int arr[N];
static int idx[N];

FT_MAIN int main(void)
{
    int direct = 0;
    int walked = 0;

    for (int i = 0; i < N; i++) {
        arr[i] = (i * 37) & 0xff;
        idx[i] = (13 * i + 1) & (N - 1);
    }

    for (int i = 0; i < N; i++) {
        direct += arr[i];
    }

    int p = 0;
    for (int i = 0; i < N; i++) {
        walked += arr[p];
        p = idx[p];
    }

    report(walked == direct && p == 0);
}
