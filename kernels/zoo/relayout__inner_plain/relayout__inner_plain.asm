{# The input and output have identical physical layouts. Stream their rows. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR2 CR0 ;;
{% if in0_d2 % 128 == 0 %}
    DEC LR2 1 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) > 1 %}
row_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.rows_last }} row_fast ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    DEC LR2 1 ; DEC LR4 1 ; SET LR11 CR0 ;;
row:
{% if in0_d2 // 128 %}
    SET LR10 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.full_width_count }} chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.outer_last }} row ;;
{% endif %}
    HALT ;;
