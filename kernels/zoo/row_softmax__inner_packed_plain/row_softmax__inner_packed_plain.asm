{% set count = (n + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set e = cr.scratch_qf ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro lut(base) %}
    SUB LR5 LR0 CR1 ;;
{% for slot in range(5) %}
    LD.LUT {{ slot }} {{ base }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endmacro %}

{# LR0 is lane zero and LR12 is lane zero of R1. Pre-increment row pointers. #}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR6 CR0 ;;
    INC LR12 128 ; SUB LR2 LR0 CR1 ; SUB LR9 LR0 CR1 ;;
    SET LR1 CR1 ; SET LR8 CR1 ;;
batch:
    INC LR6 16 ; SUB LR3 LR0 CR1 ;;
    BLT.S LR6 {{ cr.rows }} batch_ready ;;
    SET LR6 {{ cr.rows }} ;;
batch_ready:
{{ lut(cr.lut_exp2) }}
exp_row:
    SET LR4 LR2 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% for i in range(count) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1{% else %}; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% for i in range(count) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR12 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ e }} {{ cr.expbuf }} LR3 ; INC LR3 1 {% if loop.last %}; INC LR1 1 ; BLT.S LR1 LR6 exp_row{% else %}; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1{% endif %} ;;
{% endfor %}

{{ lut(cr.lut_reciprocal) }}
    SUB LR7 LR0 CR1 ;;
norm_row:
    LD.MULT R0 LR7 {{ cr.expbuf }} ; INC LR7 1 ; SET LR3 LR7 ;;
{% for i in range(count) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ e }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ e }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR3 {{ cr.expbuf }} LR0 ; INC LR3 1{% else %}; LD.MULT R0 LR7 {{ cr.expbuf }} ; INC LR7 1{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% for i in range(count) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ e }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR9 ; INC LR9 1 {% if loop.last %}; INC LR8 1 ; BLT.S LR8 LR6 norm_row{% else %}; LD.MULT.CYCLIC LR3 {{ cr.expbuf }} LR0 ; INC LR3 1{% endif %} ;;
{% endfor %}
    BLT.S LR6 {{ cr.rows }} batch ;;
    HALT ;;
