{% set full = cr.widths ~ '.L' %}
{% set single = cr.widths ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set mq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set bq = cr.qf_border ~ '.L' %}
{% set act = act_out0 | default('identity') %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR1 ;;
    INC LR10 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    ADD LR7 LR1 LR6 ; SET LR8 CR0 ;;
chunk:
    SET LR9 CR0 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR7 {{ stride }} ;;
gather:
    # Each producer row holds one column; pick this output row's lane.
    MULT.EE LR5 {{ cr.up }} 0 LR0 {{ single }} {{ iq }} ; AGG.SUM.FIRST LR9 {{ single }} ;;
    INC LR9 1 ; INC LR8 1 ;;
    BGE.S LR9 LR10 gathered ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR7 {{ stride }} ; B gather ;;
gathered:
    ACTIVATE.QUANTIZE identity {{ full }} {{ oq }} {{ cr.work }} LR0 ;;
    SET LR9 LR11 ;;
    INC LR9 {{ ko }} ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    # Normalize either sign, then bias the gate to -1 or -2 so an
    # entirely unmasked row never stores an all-zero gate.
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ mq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ mq }} ; ACC.MAX ; LD.MULT R0 LR9 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ oq }} {{ cr.work }} LR15 ;;
    LD.MULT R0 LR15 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ oq }} {{ cr.work }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR0 ;;
    # Inverse gate also undoes the gather's power-of-two scaling.
    MULT.RC.VE LR0 {{ cr.down }} 0 LR0 {{ full }} {{ oq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.down }} 0 LR0 {{ full }} {{ bq }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.down }} 0 LR0 {{ full }} {{ bq }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ oq }} {{ cr.work }} LR15 ;;
    # Cancel the sentinel terms before introducing x; otherwise the
    # subtraction would lose x on every unmasked lane.
    MULT.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ bq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ oq }} ; ACC.SUB ;;
    MULT.RC.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ oq }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ oq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR8 LR12 chunk ;;
    LD.MULT R0 LR4 {{ cr.border }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ single }} {{ bq }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act }} {{ single }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 next_row ;;
    INC LR6 1 ;;
next_row:
    BLT.S LR4 LR11 row ;;
    SET LR7 LR11 ; SET LR8 LR11 ;;
    INC LR8 {{ ko }} ;;
bottom:
    LD.MULT R0 LR7 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR7 LR8 bottom ;;
    ADD LR1 LR1 LR13 ; INC LR14 1 ;;
    SET LR7 CR0 ;;
    INC LR7 {{ in0_d0 }} ;;
    BLT.S LR14 LR7 batch ;;
    HALT ;;
