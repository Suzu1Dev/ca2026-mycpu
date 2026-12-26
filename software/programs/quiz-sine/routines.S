// SPDX-License-Identifier: MIT
    .text
    .globl quiz_f32_to_bf16
    .type quiz_f32_to_bf16, @function
quiz_f32_to_bf16:
    srli    t0, a0, 16
    li      t1, 32767
    andi    t0, t0, 1
    add     a0, a0, t1
    add     a0, a0, t0
    srli    a0, a0, 16
    ret
    .size quiz_f32_to_bf16, .-quiz_f32_to_bf16

    .globl quiz_fold
    .type quiz_fold, @function
quiz_fold:
    // In the reflected quadrant, (-angle) mod 2048 is the distance to the end.
    srli    a1, a0, 11
    andi    t0, a0, 1024
    andi    a1, a1, 1
    beqz    t0, 1f
    neg     a0, a0
1:  andi    a0, a0, 2047
    ret
    .size quiz_fold, .-quiz_fold

    .globl quiz_mulq15
    .type quiz_mulq15, @function
quiz_mulq15:
    // Use the smaller operand as multiplier. The bound on the product
    // guarantees at most 16 significant bits in that operand.
    bgeu    a0, a1, 1f
    mv      t1, a1
    mv      a1, a0
    mv      a0, t1
1:  li      a2, 0
.Lmq:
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
    bnez    a1, .Lmq
    srli    a0, a2, 15
    ret
    .size quiz_mulq15, .-quiz_mulq15

    .globl quiz_sinq
    .type quiz_sinq, @function
quiz_sinq:
    // x is a ten-bit fraction including the endpoint 1024.
    // The inner Horner value fits in 16 bits. Finish x*t / 1024 here.
    slli    t0, a0, 1
    lui     t1, %hi(.Linner)
    add     t1, t1, t0
    lhu     t1, %lo(.Linner)(t1)
    li      t2, 0
    .irp bit,1,2,4,8,16,32,64,128,256,512,1024
    andi    t0, a0, \bit
    beqz    t0, 1f
    add     t2, t2, t1
1:  slli    t1, t1, 1
    .endr
    srli    a0, t2, 10
    ret
    .size quiz_sinq, .-quiz_sinq

    .section .rodata
    .balign 2
.Linner:
    // A-B+C=32768 and A-3B+5C=0 give C=A-49152 and B=2A-81920.
    .set A, 51421
    .set C, A-49152
    .set B, A+C-32768
    .set x, 0
    .rept 1025
    .set sq, (x*x) >> 5
    .set t, B - ((C*sq) >> 15)
    .half A - ((sq*t) >> 15)
    .set x, x+1
    .endr
