// SPDX-License-Identifier: MIT
    .text
    .globl quiz_rank
    .type quiz_rank, @function
quiz_rank:
    // 1197 = 9 * (128 + 4 + 1)
    slli    t0, a0, 3
    add     t0, t0, a0
    slli    t1, t0, 7
    slli    t2, t0, 2
    add     a0, t0, a1
    add     t2, t2, t1
    add     a0, a0, t2
    ret
    .size quiz_rank, .-quiz_rank

    .macro slot ptr,tmp,base
    slli    \tmp, \ptr, 7
    slli    \ptr, \ptr, 1
    add     \tmp, \tmp, \base
    add     \ptr, \tmp, \ptr
    .endm

    .globl quiz_slot
    .type quiz_slot, @function
quiz_slot:
    // Hide the base-address dependency under the independent shifts.
    lui     t0, %hi(quiz_states)
    slli    t1, a0, 7
    slli    a0, a0, 1
    addi    t0, t0, %lo(quiz_states)
    add     t1, t1, a0
    add     a0, t1, t0
    ret
    .size quiz_slot, .-quiz_slot

    .globl quiz_state_copy
    .type quiz_state_copy, @function
quiz_state_copy:
    beq     a0, a1, .Lcopied
    lui     t0, %hi(quiz_states)
    addi    t0, t0, %lo(quiz_states)
    slot    a0,t1,t0
    slot    a1,t1,t0
    .irp k,0,16,32,48,64,80,96,112
    lw      t0, \k(a1)
    lw      t1, \k+4(a1)
    lw      t2, \k+8(a1)
    lw      t3, \k+12(a1)
    sw      t0, \k(a0)
    sw      t1, \k+4(a0)
    sw      t2, \k+8(a0)
    sw      t3, \k+12(a0)
    .endr
    lhu     t0, 128(a1)
    sh      t0, 128(a0)
.Lcopied:
    ret
    .size quiz_state_copy, .-quiz_state_copy

    .macro accumulate
    .irp mask,1,2,4,8
    andi    t1, a1, \mask
    beqz    t1, 1f
    add     t0, t0, a0
1:  slli    a0, a0, 1
    .endr
    srli    a1, a1, 4
    .endm

    .globl quiz_mul16
    .type quiz_mul16, @function
quiz_mul16:
    bgez    a1, 1f
    neg     a0, a0
    neg     a1, a1
1:  li      t0, 0
    beqz    a1, .Lmul_done
.Lmul:
    accumulate
    bnez    a1, .Lmul
.Lmul_done:
    mv      a0, t0
    ret
    .size quiz_mul16, .-quiz_mul16

    .globl quiz_net
    .type quiz_net, @function
quiz_net:
    // a2 = input, a3 = W cursor, a4 = table, a5 = Q24 sum, a6 = end
    lh      a5, 48(a1)
    mv      a2, a0
    mv      a3, a1
    addi    a4, a1, 50
    addi    a6, a1, 16
    slli    a5, a5, 12
.Lneuron:
    lh      a0, 0(a3)
    mv      a1, a2
    lh      a7, 16(a3)
    jal     t6, .Lproduct
    srai    t0, t0, 12
    lui     t1, 4
    add     t0, t0, a7
    add     t0, t0, t1
    // Clamp to [0,32767] before splitting into a segment and a fraction.
    srli    t1, t0, 15
    beqz    t1, 1f
    srai    t0, t0, 31
    not     t0, t0
    srli    t0, t0, 17
1:  srli    t1, t0, 10
    andi    a1, t0, 1023
    slli    t1, t1, 1
    add     t1, t1, a4
    lh      a7, 0(t1)
    lh      a0, 2(t1)
    lh      t3, 32(a3)
    sub     a0, a0, a7
    jal     t6, .Lproduct
    srai    t0, t0, 10
    mv      a0, t3
    add     a1, a7, t0
    bgez    a1, 2f
    neg     a1, a1
    neg     a0, a0
2:  jal     t6, .Lproduct
    addi    a3, a3, 2
    add     a5, a5, t0
    bne     a3, a6, .Lneuron
    srai    a0, a5, 12
    ret
    // Private leaf. t6 carries the return PC, so ra remains the caller's.
.Lproduct:
    li      t0, 0
.Lnet_loop:
    // Test the four bits independently before consuming their flags.
    andi    t1, a1, 1
    andi    t2, a1, 2
    andi    t4, a1, 4
    andi    t5, a1, 8
    beqz    t1, 1f
    add     t0, t0, a0
1:  beqz    t2, 2f
    slli    t1, a0, 1
    add     t0, t0, t1
2:  beqz    t4, 3f
    slli    t1, a0, 2
    add     t0, t0, t1
3:  beqz    t5, 4f
    slli    t1, a0, 3
    add     t0, t0, t1
4:  srli    a1, a1, 4
    slli    a0, a0, 4
    bnez    a1, .Lnet_loop
    jr      t6
    .size quiz_net, .-quiz_net

    .globl quiz_dfs
    .type quiz_dfs, @function
quiz_dfs:
    beqz    a0, .Lbase
    xor     t0, a0, a1
    addi    sp, sp, -16
    sw      ra, 12(sp)
    sw      t0, 8(sp)
    addi    a0, a0, -1
    jal     ra, quiz_dfs
    lw      t0, 8(sp)
    lw      ra, 12(sp)
    addi    sp, sp, 16
    add     a0, t0, a0
    ret
.Lbase:
    mv      a0, a1
    ret
    .size quiz_dfs, .-quiz_dfs
