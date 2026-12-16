{% set chunks = (s1_channels + 127) // 128 %}
{% set q = cr.qf_stats ~ '.L' %}
{% set scalar = cr.scalar ~ '.L' %}
{% set full = cr.sizes ~ '.H' %}
{% set tail = cr.sizes ~ '.L' %}

{% macro add(ds, last) %}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ; SET LR3 LR1 ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.added }} LR3 {% if not last %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR7 {{ cr.added }} LR2{% endif %} ;;
{% endmacro %}

{% for i in range(5) %}
{% if i == 0 %}SET LR7 CR0 ; INC LR2 128 ;{% elif i == 1 %}INC LR6 1 ; INC LR8 1 ;{% else %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(chunks) %}
{{ add(tail if loop.last else full, loop.last) }}
{% endfor %}

{# Keep the first chunk resident through the scalar reduction. #}
{% for i in range(chunks) %}
MULT.RC.VS {{ 'LR2' if loop.first else 'LR0' }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }} {% if not loop.last %}; LD.MULT.CYCLIC LR8 {{ cr.added }} LR0{% else %}; LD.MULT R0 LR0 {{ cr.stats }}{% endif %} ;;
{% endfor %}

{# R_ACC holds the sum s; rsqrt(s + C*eps) with sqrt(C) folded into the weight. #}
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ scalar }} {{ q }} {{ cr.work }} LR0 ; SET LR1 CR0 ;;
LD.MULT R0 LR0 {{ cr.work }} ;;

{% macro output(ds, first, last) %}
MULT.RC.VE {{ 'LR2' if first else 'LR0' }} LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_weight }}.L {{ cr.work }} LR0 ; LD.MULT R1 LR1 {{ cr.weight }} ; SET LR3 LR1 ;;
LD.MULT.CYCLIC LR0 {{ cr.work }} LR2 ;;
MULT.RC.VV LR2 R1 0 LR0 {{ ds }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if not last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.added }} LR0{% else %}; HALT{% endif %} ;;
{% endmacro %}
{% for i in range(chunks) %}
{{ output(tail if loop.last else full, loop.first, loop.last) }}
{% endfor %}
