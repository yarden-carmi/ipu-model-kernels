{% macro chunk(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
row:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for i in range((in0_d2 + 127) // 128) %}
    {{ chunk(cr.tail if loop.last else cr.full, not loop.last) }}
{% endfor %}
{% else %}
chunks:
    {{ chunk(cr.full, true) }}
    BLT.S LR2 {{ cr.chunk_limit }} chunks ;;
    {{ chunk(cr.tail, false) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.row_limit }} row ;;
    HALT ;;
