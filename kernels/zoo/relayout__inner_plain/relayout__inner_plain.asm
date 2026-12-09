{% macro copy(ds) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR1 1 ;;
plane:
    SET LR2 LR6 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
row:
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for i in range((in0_d2 + 127) // 128 - 1) %}
    {{ copy(cr.active) }}
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.skip }} ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.row_limit }} row ;;
{% else %}
    SET LR4 CR0 ;;
chunk:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunk_limit }} chunk ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.skip }} ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.row_limit }} row ;;
{% endif %}
    ADD LR6 LR6 {{ cr.chunks }} ; INC LR5 1 ; BLT.S LR5 {{ cr.plane_limit }} plane ;;
    HALT ;;
