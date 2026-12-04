{#- binary add, in0 read through its transposed view: out[d1, d2] = in0[d1 + d1s*d2] + in1[d1, d2].
    Out row r = (d1, c) holds d2 = 128c + lane; in0's element is flat index s = d1 + in0_d1*d2, read as
    row s // 128, lane s % 128: the row steps by in0_d1 // 128 per lane, the lane by in0_d1 % 128 (carry). -#}
{% set sr = in0_d1 // 128 %}
{% set sl = in0_d1 % 128 %}
{% set thr = 128 - sl %}
{% set pad = (((out0_d1 + 15) // 16) * 16 - out0_d1) * out0_d2 // 128 %}
{% macro elem(k) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR7 1 ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR1 {{ sr }} ; INC LR3 1 ;;
    BLT.S LR2 LR11 nc{{ k }} ; INC LR2 {{ sl }} ;;
    DEC LR2 128 ; INC LR1 1 ;;
nc{{ k }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 127 ; SET LR6 CR13 ; SET LR9 CR0 ;;
    INC LR9 {{ in0_d2 // 128 }} ; SET LR10 CR0 ;;
    INC LR10 128 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 {{ thr }} ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
row_start:
    SET LR1 LR15 ; SET LR2 LR14 ; SET LR3 CR0 ;;
blk:
{% for k in range(32) %}{{ elem(k) }}{% endfor %}
{% for k in range(32, 64) %}{{ elem(k) }}{% endfor %}
    LD.MULT R0 LR8 {{ cr.in1 }} ; BLT.S LR3 LR10 blk ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR12 1 ; ADD LR15 LR15 {{ cr.in0_d1 }} ;;
    INC LR8 1 ; BLT.S LR12 LR9 row_start ;;
    BLT.S LR8 LR6 ep6 ;;
{% if pad > 0 %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 {{ pad }} ;;
padloop:
    ACTIVATE.QUANTIZE identity {{ cr.none }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ;;
    INC LR8 1 ; BLT.S LR5 LR4 padloop ;;
{% endif %}
    HALT ;;
ep6:
    SET LR12 CR0 ; INC LR14 1 ;;
    BLT.S LR14 LR10 ep9 ;;
    SET LR14 CR0 ; INC LR13 1 ;;
ep9:
    SET LR15 LR13 ; BEQ LR0 CR0 row_start ;;
