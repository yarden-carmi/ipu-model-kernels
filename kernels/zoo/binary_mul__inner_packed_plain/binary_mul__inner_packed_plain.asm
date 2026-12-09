{% macro product(idx) %}
    MULT.RC.VE {{ idx }} {{ cr.fp_hi }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE {{ idx }} {{ cr.fp_lo }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.RC.VE {{ idx }} {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
outer:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 1 ;;
inner:
    {{ product('LR5') }}
    BEQ LR3 {{ cr.groups }} finish ;;
    ADD LR5 LR5 {{ cr.width }} ; BLT.S LR4 {{ cr.pack }} inner ;;
    BEQ CR0 CR0 outer ;;
finish:
    HALT ;;
