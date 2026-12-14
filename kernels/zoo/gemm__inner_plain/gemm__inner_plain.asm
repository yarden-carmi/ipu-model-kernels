{% set full = cr.masks ~ '.L' %}
{% set tail = cr.masks ~ '.H' %}
{% set sq = cr.scratch_qf ~ '.L' %}
{% set one = cr.scratch_qf ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro mac(mode, next, branch='') -%}
MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{{ mode }}{% if next %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}{{ branch }} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR6 1 ; {% endif %}LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR10 CR1 ; INC LR9 128 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ; SET LR12 LR7 ;;
    SET LR15 CR1 ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range((s0_k + 127) // 128) %}
{% set count = [128, s0_k - 128*j] | min %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ; SET LR14 CR0 ;;
{% if count > 1 %}
    {% if count >= 3 %}INC LR14 {{ count - 3 }}{% else %}DEC LR14 1{% endif %} ; INC LR6 1{% if not loop.first %} ; DEC LR3 1{% endif %} ;;
{% if loop.first %}
    {{ mac('.FIRST', true) }}
{% endif %}
{% if count > (2 if loop.first else 1) %}
k_{{ j }}:
    {{ mac('', true, ' ; INC LR3 1 ; BLT.S LR3 LR14 k_' ~ j) }}
{% endif %}
    {{ mac('', not loop.last, ' ; INC LR3 1' ~ (' ; INC LR4 1 ; LD.MULT R0 LR7 ' ~ cr.in1 if loop.last else '')) }}
{% else %}
    INC LR6 1 ;;
    {{ mac('.FIRST' if loop.first else '', not loop.last, ' ; INC LR4 1 ; LD.MULT R0 LR7 ' ~ cr.in1 if loop.last else '') }}
{% endif %}
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.tmp }} LR15 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;

{# Reduce just this row; scratch slots 0 and 1 hold the scalar and a product tile. #}
    SET LR15 CR1 ;;
    INC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9 ;;
{% for j in range((out0_d2 + 127) // 128) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VS LR9 0 LR0 {{ ds }} {{ sq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ sq }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR9 LR0 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ sq }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ sq }} {{ cr.tmp }} LR0 ;;
    SET LR15 CR1 ; SET LR13 CR0 ;;
    INC LR15 1 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% for j in range((out0_d2 + 127) // 128) %}
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR13 {{ cr.gamma }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR9 ;;
    MULT.RC.VE LR9 LR9 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
{% if not loop.last %}
    INC LR15 1 ; INC LR13 1 ; INC LR12 1 ;;
{% endif %}
{% endfor %}
    SET LR5 LR6 ; BLT.S LR7 {{ cr.output_rows }} row ;;
    HALT ;;
