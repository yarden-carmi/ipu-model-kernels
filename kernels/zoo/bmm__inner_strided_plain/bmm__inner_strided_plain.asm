{% set ds = cr.width ~ '.L' %}
{% set one = cr.width ~ '.H' %}
{% set qa = cr.qf_in0 ~ '.L' %}
{% set qlog = cr.qf_out0 ~ '.L' %}
{% set qexp = cr.internal ~ '.H' %}
{% macro lut(base) %}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR11 ; INC LR11 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ qa }} ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR12 CR1 ; SET LR13 CR1 ; SET LR14 CR0 ;;
    INC LR13 2 ; INC LR14 128 ;;
head:
    SET LR6 LR1 ; SET LR7 {{ cr.s0_m }} ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 LR4 ; SET LR9 LR2 ;;
{% if 128 % s0_k != 0 %}
    ADD LR11 LR2 {{ cr.s0_k }} ; BGE.S LR14 LR11 query_ready ;;
    ADD LR11 LR6 CR1 ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
query_ready:
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; SET LR10 {{ cr.s0_k }} ;;
{% if s0_k <= 32 %}
{% for i in range(s0_k) %}
    {% if not loop.first %}INC LR9 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    {% endif %}{{ mac(loop.first) }} ;;
{% endfor %}
{% else %}
    {{ mac(true) }} ;;
feature:
    INC LR9 1 ; INC LR8 1 ; DEC LR10 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    {{ mac() }} BLT.S CR1 LR10 feature ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qlog }} {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qlog }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qlog }} {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ ds }} {{ qlog }} ; ACC.ADD.FIRST ;;
    MULT.EE LR14 {{ cr.log_scale }} 0 LR0 {{ ds }} {{ qlog }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qexp }} {{ cr.tmp }} LR13 ;;
{{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ qexp }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qexp }} {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qexp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qexp }} {{ cr.tmp }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qexp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR6 LR6 LR15 ; DEC LR7 1 ; BNE LR7 CR1 row ;;
    ADD LR4 LR4 {{ cr.s0_k }} ; ADD LR2 LR2 {{ cr.s0_k }} ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR14 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
