// SPDX-License-Identifier: MIT
// T4 Q3: read mcycle with csrr in every iteration of a loop.
#include <stdint.h>
#include <stdio.h>

int main(void)
{
    uint32_t acc = 0;

    for (int i = 0; i < 16; i++) {
        uint32_t v;
        __asm__ volatile(
            ".option push\n\t"
            ".option arch, +zicsr\n\t"
            "csrr %0, mcycle\n\t"
            ".option pop"
            : "=r"(v));
        acc += v;
    }
    printf("acc: %u\n", (unsigned) acc);
    return 0;
}
