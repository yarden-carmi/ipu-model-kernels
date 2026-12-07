{% macro product() %}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
{% endmacro %}
{% macro store() %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; BEQ {{ cr.last_row }} CR0 single ;;
    DEC LR1 1 ;;
loop:
    {{ product() }} ; {{ store() }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate }} loop ;;
    {{ product() }} ; {{ store() }} ; INC LR1 1 ;;
    {{ store() }} ; INC LR1 1 ; HALT ;;
single:
    {{ product() }} ; {{ store() }} ; HALT ;;
