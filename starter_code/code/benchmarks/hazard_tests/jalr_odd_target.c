/* A jalr whose target has bit 0 set.
 *
 * RISC-V says a jalr clears bit 0 of its target, so a target computed as
 * address | 1 must still land on the even address. This core resolves jalr in
 * decode, and that path has its own adder; if it forgets the mask the PC goes
 * odd and every later address is off by one. Compiled code rarely computes an
 * odd target, so nothing else in the suite would catch it.
 *
 * The call goes through an assembly block because the compiler would otherwise
 * align or reject the odd pointer before it reached the hardware.
 */
#include "feature_test.h"

static volatile int reached;

__attribute__((noinline)) static void marker(void)
{
    /* Read the PC where it landed. The instruction array ignores the low bits
       of the address, so a landed PC of ...45 would still fetch the right word
       and run correctly -- only an auipc shows that the PC itself is odd. */
    unsigned long here;
    __asm__ volatile("auipc %0, 0" : "=r"(here));
    reached = (here & 1u) ? 2 : 1;
}

FT_MAIN int main(void)
{
    reached = 0;

    /* odd target: the low bit must be cleared by the jalr */
    void (*volatile fn)(void) = (void (*)(void))(((unsigned long)marker) | 1u);

    /* The target is C code, so every caller-saved register must be declared
       clobbered; without that the compiler keeps `reached`'s address in a
       register the callee overwrites and the check reads nonsense. */
    __asm__ volatile("jalr ra, 0(%0)"
                     : : "r"(fn)
                     : "ra", "a0", "a1", "a2", "a3", "a4", "a5",
                       "t0", "t1", "t2", "t3", "t4", "t5", "t6", "memory");

    report(reached == 1);
}
