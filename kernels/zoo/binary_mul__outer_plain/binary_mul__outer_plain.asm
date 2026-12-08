{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
spatial_loop:
    SET LR2 CR0 ;;
chunk_loop:
    INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} last ;;
    DEC LR2 1 ;;
    {{ row(cr.full ~ '.L') }}
    B chunk_loop ;;
last:
    DEC LR2 1 ;;
    {{ row(cr.tail ~ '.L') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.spatial }} spatial_loop ;;
    HALT ;;
