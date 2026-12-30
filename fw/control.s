# RV32 bare metal. Register-only main, separate interrupt shadow bank.
.text
_start:
    li s0, 0x40000000
    la t0, handler
    csrw mtvec, t0
    li t0, 2048
    csrw mie, t0
    csrsi mstatus, 8
    li s1, 25
    li s2, 20
    sw s2, 0(s0)
poll:
    lw t0, 0(s0)
    andi t1, t0, 1
    bnez t1, safety
    andi t1, t0, 2
    bnez t1, sample
    andi t1, t0, 4
    bnez t1, fan
    andi t1, t0, 8
    bnez t1, report
    j poll
safety:
    lw t2, 20(s0)
    li t3, 3
    beq t2, t3, hang
    li t3, 2
    bne t2, t3, check_temp
    li t4, 55
slow_check:
    addi t4, t4, -1
    bnez t4, slow_check
check_temp:
    lw t2, 4(s0)
    slti t3, t2, 85
    xori t3, t3, 1
    sw t3, 8(s0)
    j poll
sample:
    lw s1, 4(s0)
    sw s1, 12(s0)
    j poll
fan:
    li s2, 20
    slti t2, s1, 40
    bnez t2, apply
    li s2, 40
    slti t2, s1, 55
    bnez t2, apply
    li s2, 80
    slti t2, s1, 70
    bnez t2, apply
    li s2, 100
apply:
    sw s2, 16(s0)
    j poll
report:
    lw t2, 20(s0)
    li t3, 1
    bne t2, t3, send
    li t4, 55
slow_report:
    addi t4, t4, -1
    bnez t4, slow_report
send:
    lw t2, 24(s0)
    slli t2, t2, 8
    or t2, t2, s1
    sw t2, 24(s0)
    j poll
hang:
    j hang
handler:
    li t0, 0x40000000
    csrr t1, mcause
    sw t1, 28(t0)
    mret
