// SPDX-License-Identifier: MIT
// Bit fields are disjoint. Shift register fields before merging the immediate.
    .text
    .globl quiz_mk_i
    .type quiz_mk_i, @function
quiz_mk_i:
    slli    a1, a1, 12
    slli    a2, a2, 7
    slli    a3, a3, 15
    slli    a4, a4, 20
    or      a0, a0, a1
    or      a2, a2, a3
    or      a0, a0, a4
    or      a0, a0, a2
    ret
    .size quiz_mk_i, .-quiz_mk_i

    .macro fields opcode
    slli    a0, a0, 12
    slli    a1, a1, 15
    slli    a2, a2, 20
    ori     a0, a0, \opcode
    or      a1, a1, a2
    or      a0, a0, a1
    .endm

    .globl quiz_mk_s
    .type quiz_mk_s, @function
quiz_mk_s:
    fields  0x23
    andi    t0, a3, -32
    andi    t1, a3, 31
    slli    t0, t0, 20
    slli    t1, t1, 7
    or      a0, a0, t0
    or      a0, a0, t1
    ret
    .size quiz_mk_s, .-quiz_mk_s

    .globl quiz_mk_b
    .type quiz_mk_b, @function
quiz_mk_b:
    // The two high bits select the sign, the split bit and the opcode.
    // Arithmetic shift gives a signed table index in [-2,1].
    srai    t0, a3, 11
    lui     t1, %hi(.Lbmid)
    slli    a1, a1, 15
    slli    t0, t0, 2
    andi    t2, a3, 2016
    andi    t3, a3, 30
    add     t0, t1, t0
    or      a2, a2, t2
    slli    a0, a0, 12
    lw      t0, %lo(.Lbmid)(t0)
    slli    t3, t3, 7
    slli    a2, a2, 20
    or      a0, a0, a1
    or      t0, t0, t3
    or      a0, a0, a2
    or      a0, a0, t0
    ret
    .size quiz_mk_b, .-quiz_mk_b

    .globl quiz_mk_j
    .type quiz_mk_j, @function
quiz_mk_j:
    // Since the offset is signed, bit 31 is a copy of off[20].
    srli    t1, a1, 11
    andi    t0, a1, 2046
    lui     t2, 0x800ff
    andi    t1, t1, 1
    and     t2, t2, a1
    slli    a0, a0, 7
    or      t0, t0, t1
    ori     a0, a0, 111
    slli    t0, t0, 20
    or      a0, a0, t2
    or      a0, a0, t0
    ret
    .size quiz_mk_j, .-quiz_mk_j

    .globl quiz_mk_u
    .type quiz_mk_u, @function
quiz_mk_u:
    slli    a1, a1, 7
    slli    a2, a2, 12
    or      a0, a0, a1
    or      a0, a0, a2
    ret
    .size quiz_mk_u, .-quiz_mk_u

    .section .rodata
    .balign 4
    .word   0x80000063, 0x800000e3
.Lbmid:
    .word   0x00000063, 0x000000e3
