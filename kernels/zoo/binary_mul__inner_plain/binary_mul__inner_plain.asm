{% macro product(ds) %}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H grouped ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    BEQ LR1 {{ cr.last_row }} single ; DEC LR1 1 ;;
loop:
    {{ product(cr.ds_pair ~ '.H') }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
    {{ product(cr.ds_pair ~ '.H') }} ; INC LR1 1 ;;
    HALT ;;
single:
    {{ product(cr.ds_pair ~ '.H') }} ;;
    HALT ;;
grouped:
    SET LR3 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    {{ product(cr.ds_pair ~ '.H') }} ; INC LR1 1 ; BEQ CR0 CR0 chunk ;;
last:
    {{ product(cr.ds_pair ~ '.L') }} ; INC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ; BLT.S LR2 {{ cr.groups }} chunk ;;
    HALT ;;
