{% macro add(mask) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% if (out0_d1 * out0_d2) % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * ((out0_d1 * out0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR14 loop ;;
{% endif %}
    {{ add('CR15.L') }}
{% else %}
    SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ;;
{% if out0_d1 * out0_d2 > 128 %}
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add('CR15.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.packed_blocks }} row ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.packed_tail ~ '.L') }}
    INC LR5 1 ; BLT.S LR5 LR10 batch ;;
{% endif %}
    HALT ;;
