// SPDX-License-Identifier: MIT
// RV32I arithmetic. a2-a4 and temporaries are caller-saved.
    .text

// Consume four bits per group. Only the low 32 product bits are needed.
    .macro product4
    // Test the four bits independently before consuming their flags.
    andi    t0, a1, 1
    andi    t1, a1, 2
    andi    t2, a1, 4
    andi    t3, a1, 8
    beqz    t0, 1f
    add     a2, a2, a0
1:  beqz    t1, 2f
    slli    t4, a0, 1
    add     a2, a2, t4
2:  beqz    t2, 3f
    slli    t4, a0, 2
    add     a2, a2, t4
3:  beqz    t3, 4f
    slli    t4, a0, 3
    add     a2, a2, t4
4:  srli    a1, a1, 4
    slli    a0, a0, 4
    .endm

    .globl quiz_mulu
    .type quiz_mulu, @function
quiz_mulu:
    li      a2, 0
.Lmul:
    product4
    bnez    a1, .Lmul
    mv      a0, a2
    ret
    .size quiz_mulu, .-quiz_mulu

    .globl quiz_qmul15
    .type quiz_qmul15, @function
quiz_qmul15:
    bgez    a1, .Lqpos
    neg     a0, a0
    neg     a1, a1
.Lqpos:
    // Add 16384 for positive, 16383 for negative before arithmetic shift.
    srai    t1, a0, 31
    li      a2, 16384
    add     a2, a2, t1
.Lq:
    product4
    bnez    a1, .Lq
    srai    a0, a2, 15
    ret
    .size quiz_qmul15, .-quiz_qmul15

// Count leading zeros with two coarse tests and an 8-bit table.

// The small table contains clz within a byte. Track the leading bytes separately.
    .macro clz32 x, out, tmp, tab, dst
    li      \out, 24
    srli    \tmp, \x, 16
    beqz    \tmp, 1f
    li      \out, 8
    mv      \x, \tmp
1:  srli    \tmp, \x, 8
    beqz    \tmp, 2f
    addi    \out, \out, -8
    mv      \x, \tmp
2:  lui     \tab, %hi(.Lclz)
    add     \tab, \tab, \x
    lbu     \tmp, %lo(.Lclz)(\tab)
    add     \dst, \out, \tmp
    .endm

    .globl quiz_udivmod
    .type quiz_udivmod, @function
quiz_udivmod:
    bltu    a0, a1, .Lsmall
    li      t0, 1
    beq     a1, t0, .Lbyone
    mv      a2, a1
    clz32   a2, t0, t1, t2, t0
    sll     t1, a1, t0
    mv      a1, a0
    li      a0, 0
    // Enter the descending ladder at the highest possible quotient bit.
    // Every step contains five 32-bit instructions, including the skipped sub.
    slli    t2, t0, 2
    add     t2, t2, t0
    slli    t2, t2, 2
    lla     t3, .Lbit0
    sub     t3, t3, t2
    jr      t3
    .rept 31
    slli    a0, a0, 1
    bltu    a1, t1, 1f
    sub     a1, a1, t1
    ori     a0, a0, 1
1:  srli    t1, t1, 1
    .endr
.Lbit0:
    slli    a0, a0, 1
    bltu    a1, t1, 2f
    ori     a0, a0, 1
    sub     a1, a1, t1
2:  ret
.Lsmall:
    mv      a1, a0
    li      a0, 0
    ret
.Lbyone:
    li      a1, 0
    ret
    .size quiz_udivmod, .-quiz_udivmod

    .globl quiz_isqrt
    .type quiz_isqrt, @function
quiz_isqrt:
    mv      a1, a0
    li      a0, 0
    // t0 is the square of the next candidate bit. Skip empty high bytes.
    srli    t1, a1, 24
    bnez    t1, .Lroot15
    srli    t1, a1, 16
    bnez    t1, .Lroot11
    srli    t1, a1, 8
    bnez    t1, .Lroot7
    j       .Lroot3
    .irp i,15,14,13,12,11,10,9,8,7,6,5,4,3,2,1,0
.Lroot\i:
    li      t0, (1 << (2 * \i))
    add     t1, a0, t0
    srli    a0, a0, 1
    bltu    a1, t1, 1f
    sub     a1, a1, t1
    add     a0, a0, t0
1:
    .endr
    ret
    .size quiz_isqrt, .-quiz_isqrt

    .globl quiz_smin
    .type quiz_smin, @function
quiz_smin:
    slt     t0, a1, a0
    xor     t1, a0, a1
    neg     t0, t0
    and     t1, t1, t0
    xor     a0, a0, t1
    ret
    .size quiz_smin, .-quiz_smin

    .globl quiz_clz5
    .type quiz_clz5, @function
quiz_clz5:
    clz32   a0, a1, t1, t2, a0
    ret
    .size quiz_clz5, .-quiz_clz5

    .section .rodata
.Lclz:
    .byte 8
    .set n, 1
    .set z, 7
    .rept 8
    .fill n, 1, z
    .set n, n*2
    .set z, z-1
    .endr
