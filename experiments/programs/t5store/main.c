// SPDX-License-Identifier: MIT
// T5 Q3: cycles per store to a VGA palette entry and to RAM.
#include <mmio.h>
#include <stdint.h>
#include <stdio.h>

#define ZICSR_ON ".option push\n.option arch, +zicsr\n"
#define ZICSR_OFF "\n.option pop"
#define CSRR(csr)                                                         \
    ({                                                                    \
        uint32_t v_;                                                      \
        __asm__ volatile(ZICSR_ON "csrr %0, " #csr ZICSR_OFF : "=r"(v_)); \
        v_;                                                               \
    })

static volatile uint32_t ram[64];
static volatile uint32_t sink;

static uint32_t bench_palette(int n)
{
    uint32_t t0 = CSRR(mcycle);
    for (int i = 0; i < n; i++)
        *(volatile uint32_t *) (VGA_BASE + VGA_PALETTE +
                                4u * (uint32_t) (i & 15)) = (uint32_t) i;
    uint32_t t1 = CSRR(mcycle);
    return t1 - t0;
}

static uint32_t bench_ram(int n)
{
    uint32_t t0 = CSRR(mcycle);
    for (int i = 0; i < n; i++)
        ram[i & 63] = (uint32_t) i;
    uint32_t t1 = CSRR(mcycle);
    return t1 - t0;
}

int main(void)
{
    uint32_t p8 = bench_palette(8), p40 = bench_palette(40);
    uint32_t r8 = bench_ram(8), r40 = bench_ram(40);
    sink = ram[0];
    printf("palette: n=8 %u cycles, n=40 %u cycles, slope %u/32\n",
           (unsigned) p8, (unsigned) p40, (unsigned) (p40 - p8));
    printf("ram: n=8 %u cycles, n=40 %u cycles, slope %u/32\n", (unsigned) r8,
           (unsigned) r40, (unsigned) (r40 - r8));
    return 0;
}
