{% if out0_d3 <= 128 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
outer:
{% if (out0_d3 + 127) // 128 <= 32 %}
{% for i in range((out0_d3 + 127) // 128 - 1) %}
    {{ add_row(cr.full ~ '.L') }}
{% endfor %}
    {{ add_row(cr.tail ~ '.L') }}
    BLT.S LR4 {{ cr.rows }} outer ;;
    HALT ;;
{% else %}
    SET LR3 {{ cr.blocks }} ;;
block:
    BEQ LR3 CR1 tail ; DEC LR3 1 ;;
    {{ add_row(cr.full ~ '.L') }}
    BEQ CR0 CR0 block ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    BLT.S LR4 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
{% endif %}
