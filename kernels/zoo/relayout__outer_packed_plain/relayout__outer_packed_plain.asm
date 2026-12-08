{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR1 ;;
    BNE {{ cr.groups }} CR1 pixel ;;
    BNE {{ cr.rowgroup }} CR1 pair ;;
single:
    {{ copy(cr.tail) }} ; BLT.S LR2 {{ cr.last }} single ;;
    HALT ;;
pair:
    {{ copy(cr.tail) }} ;;
    {{ copy(cr.tail2) }} ; BLT.S LR2 {{ cr.last }} pair ;;
    HALT ;;
pixel:
    SET LR3 CR1 ;;
group:
    BEQ LR3 {{ cr.groups }} tail ;;
    {{ copy(cr.normal) }} ;;
    BEQ {{ cr.rowgroup }} CR1 next ;;
    {{ copy(cr.normal2) }} ;;
next:
    INC LR3 1 ; BNE CR0 CR1 group ;;
tail:
    {{ copy(cr.tail) }} ;;
    BEQ {{ cr.rowgroup }} CR1 endpixel ;;
    {{ copy(cr.tail2) }} ;;
endpixel:
    INC LR4 1 ; BLT.S LR4 {{ cr.in0_d2 }} pixel ;;
    HALT ;;
