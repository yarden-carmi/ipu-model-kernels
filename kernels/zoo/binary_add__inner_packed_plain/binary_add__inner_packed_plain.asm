{% macro add_row(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {{ branch }} ;;
{% endmacro %}
{% macro stream(count, label, limit) %}
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if count > 1 %}
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 LR1 ; INC LR1 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
{% endmacro %}
batch:
{% if out0_d1 // 256 %}
    SET LR2 CR0 ;;
group:
    {{ stream(2 * out0_d2, 'full_row', cr.full_limit) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups_limit }} group ;;
{% endif %}
{% if out0_d1 % 256 %}
{% if (out0_d1 % 256 * out0_d2) // 128 %}
    {{ stream((out0_d1 % 256 * out0_d2) // 128, 'valid_row', cr.valid_limit) }}
{% endif %}
{% if (out0_d1 % 256 * out0_d2) % 128 %}
    {{ add_row(cr.tail ~ '.L') }}
{% endif %}
{% if 2 * out0_d2 - (out0_d1 % 256 * out0_d2 + 127) // 128 %}
    SET LR4 CR0 ;;
pad_row:
    SET LR11 LR1 ; INC LR1 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S LR4 {{ cr.pad_limit }} pad_row ;;
{% endif %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR15 batch ;;
    HALT ;;
