{% macro load_weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(i, label) %}
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 {% if i == 61 %}; SUB LR7 LR7 {{ cr.in0_d3 }}{% elif i == 62 %}; INC LR2 1{% elif i == 63 %}; BNE LR7 CR0 {{ label }}{% endif %} ;;
{% endmacro %}
{% macro dot(label) %}
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
{{ label }}:
LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
DEC LR3 1 ;;
{% for i in range(32) %}{{ mac(i * 2, label) }}{{ mac(i * 2 + 1, label) }}{% endfor %}
{% endmacro %}
SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
DEC LR5 1 ; SET LR13 CR0 ; SET LR15 {{ cr.in0_d0 }} ;;
batch:
SET LR12 LR13 ; SET LR14 {{ cr.out0_d1 }} ;;
DEC LR12 1 ;;
row:
SET LR6 {{ cr.tiles }} ;;
copy:
LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ; INC LR12 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR6 1 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; BNE LR6 CR0 copy ;;
SUB LR12 LR12 {{ cr.tiles }} ;;
ADD LR12 LR12 {{ cr.stride }} ;;
SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
DEC LR4 1 ;;
{{ load_weight() }} ;;
{% if n <= 512 %}
{% for t in range((n + 127) // 128) %}
{{ dot('chunk' ~ t) }}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {% if loop.last %}; SET LR8 LR2 ; DEC LR14 1{% endif %} ;;
{% endfor %}
{% else %}
tile:
{{ dot('chunk') }}
DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; DEC LR14 1 ;;
{% endif %}
BNE LR14 CR0 row ;;
ADD LR13 LR13 {{ cr.tiles }} ; DEC LR15 1 ;;
BNE LR15 CR0 batch ;;
HALT ;;
