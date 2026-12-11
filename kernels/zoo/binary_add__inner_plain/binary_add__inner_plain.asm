{% if in0_d3 == 64 and in0_d2 % 2 == 0 %}
{% macro pair(prefetch) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if prefetch %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 {% if prefetch %}; INC LR1 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR2 ; BLT.S LR5 {{ cr.last }} loop{% endif %} ;;
{% endmacro %}
    INC LR2 128 ; INC LR3 64 ; DEC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR2 ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 1) // 2) > 1 %}
loop:
    {{ pair(true) }}
{% endif %}
    {{ pair(false) }}
{% else %}
    DEC LR1 1 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
{% endif %}
    HALT ;;
