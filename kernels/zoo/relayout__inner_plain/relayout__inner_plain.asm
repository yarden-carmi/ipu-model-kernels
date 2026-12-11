    SET LR0 CR0 ; SET LR4 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
row:
    {% if (in0_d2 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% for i in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.active) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% else %} ; INC LR11 1 ; BLT.S LR11 {{ cr.logical_rows }} row{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR10 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.chunks }} chunk ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.logical_rows }} row ;;
    {% endif %}
    HALT ;;
