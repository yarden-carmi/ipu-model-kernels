{% macro affine(next_input, next_channel, first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {% if next_channel %}INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; {% elif first %}LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; {% endif %};;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if next_input %}LD.MULT R0 LR10 {{ cr.in0 }} ; {% endif %}{% if next_channel %}LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; {% if next_channel %}LD.MULT R0 LR10 {{ cr.in0 }} ; BLT.S LR6 {{ cr.channels }} channel ; {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    INC LR2 128 ; DEC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
channel:
{% for i in range(blocks - 1) %}
    {{ affine(true, false, i == 0) }}
{% endfor %}
    {{ affine(false, true) }}
    HALT ;;
