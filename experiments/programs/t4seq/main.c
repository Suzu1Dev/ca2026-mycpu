// SPDX-License-Identifier: MIT
// T4 Q2: the assigned sequence multiply-store (data):
//   mul a1, t1, t1 ; sw a1, 4(t2)
// in a loop. Built for rv32im_zicsr; run on each pipeline variant.
#include <stdint.h>
#include <stdio.h>

int main(void)
{
    volatile uint32_t out[4] = {0, 0, 0, 0};
    uint32_t t1 = 3;
    uint32_t t2 = (uint32_t) (uintptr_t) &out[0] - 4u;

    for (int i = 0; i < 16; i++) {
        __asm__ volatile(
            ".option push\n\t"
            ".option arch, +m\n\t"
            "mul a1, %1, %1\n\t"
            "sw  a1, 4(%0)\n\t"
            ".option pop"
            :
            : "r"(t2), "r"(t1)
            : "a1", "memory");
        t1 += 1u;
    }
    printf("out: %u %u\n", (unsigned) out[0], (unsigned) out[1]);
    return 0;
}
