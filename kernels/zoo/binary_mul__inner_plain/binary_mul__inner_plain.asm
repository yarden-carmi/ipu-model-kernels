{% macro product(ds) %}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
scanline:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR2 {{ cr.full_chunks }} ; BEQ {{ cr.full_chunks }} CR0 tail ;;
full:
    {{ product(cr.ds_full) }}
    ; INC LR1 1 ; INC LR3 1 ; DEC LR2 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S CR1 LR2 full ;;
tail:
    {{ product(cr.ds_tail) }}
    ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_group }} scanline ;;
    HALT ;;
