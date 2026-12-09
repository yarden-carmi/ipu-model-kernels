{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
{% macro pipelined(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro group(last) %}
{% for i in range((out0_d1 + 127) // 128) %}
    {{ pipelined(cr.tail if i == (out0_d1 + 127) // 128 - 1 else cr.packed_mask, not last or i != (out0_d1 + 127) // 128 - 1) }}
{% endfor %}
{% endmacro %}
{% if (out0_d1 + 127) // 128 <= 32 %}
    SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 > 1 %}
outer_fast:
    {{ group(false) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.outer_penultimate }} outer_fast ;;
{% endif %}
    {{ group(true) }}
{% else %}
    SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ;;
inner:
    {{ add_row(cr.packed_mask) }}
    INC LR3 1 ; BLT.S LR3 {{ (out0_d1 + 127) // 128 - 2 }} inner ;;
    {{ add_row(cr.tail) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.outer_rows }} outer ;;
{% endif %}
    HALT ;;
