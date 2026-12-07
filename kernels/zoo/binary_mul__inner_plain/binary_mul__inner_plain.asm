{% macro product(ds) %}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
group:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
stream:
    {{ product(cr.ds_full) }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks }} stream ;;
tail:
    {{ product(cr.ds_tail) }} ; INC LR1 1 ; BLT.S LR2 {{ cr.last }} group ;;
    HALT ;;
