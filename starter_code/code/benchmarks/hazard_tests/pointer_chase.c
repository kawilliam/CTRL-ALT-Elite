/* Pointer chasing through a linked structure held in memory.
 *
 * The next address is loaded from the current node, so every step is a load
 * whose address is the previous load's result. Unlike load_use_chain this walks
 * several laps, so the same nodes are revisited and the forwarding path is
 * exercised hot rather than cold.
 *
 * Checked against a direct sum over the same nodes: three laps must equal three
 * times that sum, and the walk must return to the head.
 */
#include "feature_test.h"

#define N    48
#define LAPS 3

static int value[N];
static int next[N];

FT_MAIN int main(void)
{
    int direct = 0;
    int chased = 0;

    for (int i = 0; i < N; i++) {
        value[i] = (i * 29) & 0x7f;
        next[i] = (i + 1 == N) ? 0 : i + 1;   /* no modulo: RV32I would need libgcc */
        direct += value[i];
    }

    int p = 0;
    for (int i = 0; i < N * LAPS; i++) {
        chased += value[p];
        p = next[p];
    }

    report(chased == direct * LAPS && p == 0);
}
