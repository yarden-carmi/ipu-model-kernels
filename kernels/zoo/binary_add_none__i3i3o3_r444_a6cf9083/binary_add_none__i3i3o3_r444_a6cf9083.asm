{% if (out0_d2 % (128 // out0_d3) == 0 or out0_d2 < (128 // out0_d3)) and out0_d1 * out0_d0 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) > 1 %}
{% set mask = cr.tail_mask if out0_d2 < (128 // out0_d3) else cr.full_mask %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.last }} fast_row ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; HALT ;;
{% else %}
{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    INC LR2 128 ;;
loop:
{% if out0_d2 % (128 // out0_d3) != 0 and out0_d2 >= (128 // out0_d3) %}
    BEQ LR3 {{ cr.plane_rows }} tail ;;
    {{ add(cr.full_mask ~ '.L') }}
    INC LR3 1 ; B next ;;
tail:
    {{ add(cr.tail_mask ~ '.L') }}
    SET LR3 CR0 ;;
next:
{% elif out0_d2 % (128 // out0_d3) != 0 %}
    {{ add(cr.tail_mask ~ '.L') }}
{% else %}
    {{ add(cr.full_mask ~ '.L') }}
{% endif %}
    INC LR1 1 ; BLT.S LR1 {{ cr.limit }} loop ;;
    HALT ;;
{% endif %}
