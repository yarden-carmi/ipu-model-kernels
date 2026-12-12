{# With the producer using the output's lane order, the seed's scalar
   gather is a single vector accumulation. Pipeline the two operand loads. #}
{% macro begin_row(mask, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} {{ branch }} ;;
{% endmacro %}
{% macro finish_row(mask, next_row=false, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if next_row %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {{ branch }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 or out0_d2 < 128 %}
{% if out0_d0 * out0_d3 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
row:
    {{ begin_row(cr.tail ~ '.L') }}
    {{ finish_row(cr.tail ~ '.L', true, '; BLT.S LR1 ' ~ cr.penultimate ~ ' row') }}
{% endif %}
    {{ begin_row(cr.tail ~ '.L') }}
{% else %}
column:
{% if (out0_d2 - 1) // 128 <= 32 %}
{% for chunk in range((out0_d2 - 1) // 128) %}
    {{ begin_row('CR15.L') }}
    {{ finish_row('CR15.L', true) }}
{% endfor %}
{% else %}
    SET LR3 {{ cr.full_chunks }} ;;
full_row:
    {{ begin_row('CR15.L', '; DEC LR3 1') }}
    {{ finish_row('CR15.L', true, '; BLT.S CR0 LR3 full_row') }}
{% endif %}
    {{ begin_row(cr.tail ~ '.L', '; BEQ LR1 ' ~ cr.last_row ~ ' final_store') }}
    {{ finish_row(cr.tail ~ '.L', true, '; BEQ CR0 CR0 column') }}
final_store:
{% endif %}
    {{ finish_row(cr.tail ~ '.L', false, '; HALT') }}
