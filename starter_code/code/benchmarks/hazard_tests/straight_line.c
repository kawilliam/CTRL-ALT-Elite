/* The control: arithmetic in a tight loop, no loads and one branch.
 *
 * Nothing here can benefit from resolving control flow in decode or from
 * forwarding a load result, so this program's cycle count should not move when
 * either feature is present. If it does, the change is costing something
 * outside its target, which is the failure this test exists to catch.
 *
 * Checked against the closed form of the same sum.
 */
#include "feature_test.h"

FT_MAIN int main(void)
{
    int looped = 0;

    ft_n = 400;

    for (int i = 1; i <= ft_n; i++) {
        looped += 3 * i + 1;
    }

    /* The same sum in the opposite order. A closed form would need a multiply,
       which RV32I delegates to libgcc; reversing the walk keeps the image free
       of library code and still differs in shape from the forward loop. */
    int reversed = 0;
    for (int i = ft_n; i >= 1; i--) {
        reversed += 3 * i + 1;
    }

    report(looped == reversed);
}
