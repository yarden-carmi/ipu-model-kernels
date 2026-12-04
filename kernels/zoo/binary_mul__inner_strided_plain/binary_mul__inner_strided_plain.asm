{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.c0 }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.c1 }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.c2 }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.c3 }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.c4 }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
group:
    SET LR5 CR1 ;;
    BEQ LR5 {{ cr.out_chunks }} last ;;
chunk:
    {{ row(cr.ds_full ~ '.L') }}
    INC LR5 1 ; BLT.S LR5 {{ lr.penultimate }} chunk ;;
last:
    {{ row(cr.ds_tail ~ '.L') }}
    ADD LR4 LR4 {{ cr.in_chunks }} ; INC LR3 1 ;;
    SET LR1 LR4 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
