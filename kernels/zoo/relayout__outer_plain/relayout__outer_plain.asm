{# Identical source and destination row order: walk physical rows in place. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; DEC LR2 1 ;;
{% if in0_d1 > 128 and in0_d1 % 128 %}
outer:
    SET LR4 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_chunk }} chunk ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.outer_rows }} outer ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d2 * ((in0_d1 + 127) // 128) > 1 %}
row:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.penultimate }} row ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    HALT ;;
