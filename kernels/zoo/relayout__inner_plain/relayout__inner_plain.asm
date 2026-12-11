{# Both layouts have the same rows and lane axis. Stream the rows in place. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR2 {{ cr.last }} copy ;;
{% else %}
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ;;
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR5 {{ cr.full_chunks }} chunk ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR4 {{ cr.rows }} row ;;
{% endif %}
    HALT ;;
