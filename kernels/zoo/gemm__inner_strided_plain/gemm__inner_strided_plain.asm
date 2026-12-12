{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% macro mac(slot) -%}
MULT.RC.VE {{ slot }} LR3 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR10 {{ cr.s0_m }} ;;
    INC LR13 128 ; SET LR11 CR0 ;;
    INC LR11 62 ;;
{% for i in range(5) %}
    {% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR14 ;;
{% endfor %}
row:
    SET LR4 CR0 ; SET LR6 {{ lr.tiles }} ; SET LR12 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ lr.chunks }} ; MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR4 1 ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR13 ;;
lane:
    {{ mac('LR0') }} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ mac('LR13') }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR13 ; BLT.S LR3 LR11 lane ;;
    {{ mac('LR0') }} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
    {{ mac('LR13') }} ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR12 ;;
    INC LR5 1 ; INC LR12 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; SUB LR5 LR5 {{ lr.tiles }} ; SET LR6 {{ lr.tiles }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; SET LR12 CR0 ;;
sum:
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR13 ;;
    MULT.RC.VS LR13 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR12 1 ; DEC LR6 1 ; BNE LR6 CR1 sum ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR12 ; LD.MULT.CYCLIC LR0 {{ cr.norm }} LR0 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ; SET LR1 CR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ ds }} {{ q }} {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ; SET LR6 {{ lr.tiles }} ; SET LR7 CR0 ;;
    INC LR12 1 ;;
output:
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.weight }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 output ;;
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
