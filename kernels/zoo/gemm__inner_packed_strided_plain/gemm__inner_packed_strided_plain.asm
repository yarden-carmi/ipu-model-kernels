{% set FULL = cr.full ~ '.L ' ~ cr.qf_in0 ~ '.L' %}
{% set OFULL = act_out0 | default('identity') %}
# Each output row of 128 lanes = 128 n for one (m, n-tile). Lanes = k (view dim 2), in0 row (m, c) = k chunk c.
# One word per (n, chunk): MULT.RC.VV (in0 chunk x weight row (n,c)) and AGG.SUM into lane n.
# Slots: 0/128/256 = in0 chunks, 384 = bias row. LR3 = 384.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR4 CR0 ;;
    ADD LR2 LR1 LR1 ; DEC LR4 1 ;;
    ADD LR3 LR2 LR1 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.nt }} ; SET LR13 {{ cr.nt }} ; SET LR14 {{ cr.m }} ;;
    SET LR12 CR0 ;;
    INC LR12 127 ;;
mloop:
    # in0 chunks of row m: rows 3m, 3m+1, 3m+2 into slots 0, 128, 256
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR1 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR2 ;;
tloop:
    # bias row t into slot 384; ACC = bias; R0 <- W row for (t, n=0, c=0)
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR3 ; SET LR6 CR0 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ FULL }} ; ACC.ADD.FIRST ; DEC LR6 1 ; SET LR5 LR11 ; LD.MULT R0 LR5 {{ cr.w }} ;;
nloop:
    MULT.RC.VV LR0 R0 0 LR0 {{ FULL }} ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR6 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ FULL }} ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ FULL }} ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; BLT.S LR6 LR12 nloop ;;
    ACTIVATE.QUANTIZE {{ OFULL }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR10 1 ; ADD LR11 LR11 LR3 ;;
    BLT.S LR10 LR13 tloop ;;
    INC LR8 1 ; SET LR10 CR0 ; SET LR11 {{ cr.nt }} ;;
    BLT.S LR8 LR14 mloop ;;
    HALT ;;
