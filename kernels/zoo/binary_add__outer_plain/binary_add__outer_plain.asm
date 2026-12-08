{% if out0_d1 > 128 and out0_d1 % 128 != 0 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR6 1 ;;
wide_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR7 {{ cr.group_last }} wide_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR7 1 ; B wide_next ;;
wide_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR7 CR0 ;;
wide_next:
    BGE.S LR5 {{ cr.last }} wide_finish ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    B wide_loop ;;
wide_finish:
    HALT ;;
{% else %}
{% macro step(last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.limit }} loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR6 1 ;;
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    {{ step(false) }}
{% endif %}
    {{ step(true) }}
{% endif %}
