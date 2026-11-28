{% if not bias and k == 128 and n == 192 %}
{% macro special_dot(j, last=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM {{ 'LR3' if j % 2 == 0 else 'LR13' }} {{ cr.full }}.L ; INC {{ 'LR13' if j % 2 == 0 else 'LR3' }} 2 {% if not last %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w_unbiased }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR9 {{ cr.rows }} ; DEC LR5 1 ;;
special_row:
    SET LR4 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR4 1 ; DEC LR13 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w_unbiased }} LR0 ; INC LR4 1 ;;
{% for group in range(4) %}{% for j in range(32) %}{{ special_dot(j) }}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ;;
{% for group in range(2) %}{% for j in range(32) %}{{ special_dot(j, last=group == 1 and j == 31) }}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR1 special_row ;;
    HALT ;;
{% else %}
{% macro load_weight(slot) -%}
LD.MULT.CYCLIC LR4 {{ cr.w if bias else cr.w_unbiased }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro dot(scalar, first=false) %}
{% for p in range(5) %}
    MULT.RC.VE {{ 'LR1' if p % 2 else 'LR0' }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; {{ load_weight('LR1' if p % 2 == 0 and p != 4 else 'LR0') }}{% if not first and p == 0 %} ; INC LR3 1 ; DEC LR9 1{% elif not first and p == 4 %} ; BNE LR9 CR0 lane{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.slot }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight('LR0') }} ;;
tile:
    {{ dot('CR1', true) }}
    SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
    SET LR9 {{ cr.chunk }} ;;
    BLT.S LR7 LR9 short ;;
    B lane ;;
short:
    SET LR9 LR7 ;;
lane:
    {{ dot('LR3') }}
    SUB LR7 LR7 {{ cr.chunk }} ; INC LR2 1 ;;
    BGT.S LR7 CR0 chunk ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}
