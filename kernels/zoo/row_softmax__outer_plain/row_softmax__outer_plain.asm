{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set work = cr.root_qf ~ '.H' %}
{% set ds = cr.full ~ '.L' %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR1 ;;
    SET LR13 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR13 128 ;;
    INC LR9 2 ; INC LR10 3 ;;
row:
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.coef }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.coef2 }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.VE LR13 {{ cr.coef }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR13 {{ cr.coef2 }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.roots }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    SET LR8 CR0 ;;
{% for i in range(1,4) %}
    INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.roots }} LR8 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.roots }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; AGG.SUM.FIRST LR0 {{ ds }} ;;
    SET LR8 CR0 ;;
{% for i in range(1,4) %}
    INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.roots }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; AGG.SUM LR0 {{ ds }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
{{ lut(cr.lut_reciprocal) }}
    ACTIVATE.QUANTIZE reciprocal {{ ds }} {{ work }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    LD.MULT R1 LR9 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR9 ;;
    LD.MULT R1 LR9 {{ cr.tmp }} ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    SET LR8 CR0 ;;
{% for i in range(1,4) %}
    INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.roots }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.stride }} row ;;
    HALT ;;
