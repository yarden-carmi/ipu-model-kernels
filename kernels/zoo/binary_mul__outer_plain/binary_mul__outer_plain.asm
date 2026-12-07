{% macro product(mask) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.blocks }} CR1 single ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR1 1 ;;
pixel:
    SET LR2 CR0 ;;
block:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR2 1 ; BEQ LR2 {{ cr.last_block }} tail ;;
    {{ product(cr.valid) }} ; INC LR1 1 ; INC LR4 1 ; B block ;;
tail:
    {{ product(cr.tail) }} ; INC LR1 1 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.prefetch_end }} pixel ;;
    HALT ;;

single:
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; BEQ {{ cr.prefetch_end }} CR0 single_one ;;
    DEC LR1 1 ;;
stream:
    {{ product(cr.tail) }} ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.stream_limit }} stream ;;
    {{ product(cr.tail) }} ; INC LR1 1 ; HALT ;;
single_one:
    {{ product(cr.tail) }} ; HALT ;;
