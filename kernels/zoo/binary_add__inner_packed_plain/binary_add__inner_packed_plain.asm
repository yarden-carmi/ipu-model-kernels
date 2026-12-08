{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro body(tag) %}
{% if (out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3) <= 32 %}
{% for i in range((out0_d2 - 1) // (128 // out0_d3)) %}
    {{ add(cr.m0) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
chunk_{{ tag }}:
    {{ add(cr.m0) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} chunk_{{ tag }} ;;
{% endif %}
    {{ add(cr.tail) }}
{% endmacro %}
{% if out0_d2 <= 128 // out0_d3 and out0_d0 * out0_d1 > 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
fast:
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if out0_d0 * out0_d1 > 1 %}
plane:
    {{ body('loop') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.planes }} plane ;;
{% endif %}
    {{ body('final') }}
{% endif %}
    HALT ;;
