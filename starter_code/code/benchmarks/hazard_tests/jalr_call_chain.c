/* Indirect calls through a function table: one jalr per iteration.
 *
 * This is the case early resolution is for. A jalr's target comes from the
 * register file, so without decoding it in D the pipeline has to wait until
 * execute to know where to fetch next. Here every call is indirect and the
 * target changes each time, so a fetch-stage prediction cannot help either.
 *
 * The table is volatile so -O2 cannot prove which function is called and turn
 * the indirect call into a direct one.
 *
 * Checked against the same calls made directly: the sums must agree.
 */
#include "feature_test.h"

static int f0(int i) { return i; }
static int f1(int i) { return i << 1; }
static int f2(int i) { return i + 3; }
static int f3(int i) { return i ^ 5; }

typedef int (*fn)(int);

static fn volatile tbl[4] = {f0, f1, f2, f3};

FT_MAIN int main(void)
{
    int indirect = 0;
    int direct = 0;

    ft_n = 240;

    for (int i = 0; i < ft_n; i++) {
        indirect += tbl[i & 3](i);
    }

    for (int i = 0; i < ft_n; i++) {
        switch (i & 3) {
        case 0: direct += f0(i); break;
        case 1: direct += f1(i); break;
        case 2: direct += f2(i); break;
        default: direct += f3(i); break;
        }
    }

    report(indirect == direct);
}
