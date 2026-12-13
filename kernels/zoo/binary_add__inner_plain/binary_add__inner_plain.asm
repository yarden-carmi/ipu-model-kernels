{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
row:
{% if (out0_d3 + 127) // 128 <= 32 %}
{% for i in range((out0_d3 + 127) // 128) %}
    {{ add((cr.mask if loop.last else cr.full) ~ '.L') }}
{% endfor %}
{% else %}
    SET LR3 {{ cr.blocks }} ;;
chunk:
    DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ add(cr.full ~ '.L') }}
    BEQ LR0 CR0 chunk ;;
tail:
    {{ add(cr.mask ~ '.L') }}
{% endif %}
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
