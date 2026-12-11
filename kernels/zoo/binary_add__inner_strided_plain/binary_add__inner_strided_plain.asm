    SET LR5 CR0 ; SET LR6 CR0 ; SET LR4 {{ cr.minus_one }} ;;
{% macro channel_body(last=false, label='copy_row') %}
    ADD LR7 LR4 {{ cr.replica_offset }} ; SET LR1 LR6 ; SET LR9 CR0 ; LD.MULT R0 LR6 {{ cr.in2 }} ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 2 ; INC LR9 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR9 {{ cr.copy_limit }} {{ label }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {% if last %}; HALT{% else %}; SET LR4 LR7 ; INC LR5 1 ; INC LR6 1{% endif %} ;;
{% endmacro %}
{% if in0_d0 * in0_d1 == 2 %}
    {{ channel_body(false, 'copy_first') }}
    {{ channel_body(true, 'copy_last') }}
{% else %}
channel:
    {{ channel_body(false) }}
    BLT.S LR5 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
