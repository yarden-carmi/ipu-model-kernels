{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% if out0_d0 == 1 and out0_d2 % (128 // out0_d3) == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
{% else %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR8 CR0 ; SET LR9 LR5 ;;
batch:
    SET LR1 LR9 ; SET LR10 CR0 ;;
group:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ;;
{% if out0_d2 % (128 // out0_d3) != 0 %}
    BEQ LR10 {{ cr.groups }} last_group ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B stored ;;
{% if out0_d2 % (128 // out0_d3) != 0 %}
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% endif %}
stored:
    INC LR1 1 ; INC LR7 1 ; BLT.S LR10 {{ cr.groups }} group ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.batches }} batch ;;
    ADD LR5 LR5 {{ cr.groups }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
{% endif %}
    HALT ;;
