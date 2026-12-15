{% macro add(mask, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR4 LR1 {% if prefetch %}; ADD LR5 LR1 CR1{% endif %} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
row_loop:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (in0_d3 + 127) // 128 <= 32 %}
{% for i in range((in0_d3 + 127) // 128) %}
{{ add(cr.tail if loop.last else 'CR15', not loop.last) }}
{% endfor %}
{% else %}
chunk_loop:
{{ add('CR15', true) }}
    BLT.S LR2 {{ cr.last_chunk }} chunk_loop ;;
{{ add(cr.tail) }}
{% endif %}
    BLT.S LR1 {{ cr.rows }} row_loop ;;
    HALT ;;
