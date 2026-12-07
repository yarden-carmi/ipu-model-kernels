{% macro row(ds, loop=false) %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR8 ;;
    MULT.RC.VE LR8 {{ cr.top }} 0 LR8 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    MULT.RC.VE LR8 {{ cr.base }} 0 LR8 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if loop %}; INC LR7 1 ; BLT.S LR7 {{ cr.blocks_last }} block {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 LR2 ;;
channel:
    SET LR5 CR0 ; SUB LR6 LR4 CR1 ;;
column:
    SET LR7 CR1 ;;
    BEQ {{ cr.blocks }} CR1 tail ;;
block:
    {{ row(cr.ds_full ~ '.L', true) }}
tail:
    {{ row(cr.ds_full ~ '.H') }}
    ADD LR6 LR6 {{ cr.skip }} ; INC LR5 1 ; BLT.S LR5 {{ cr.column_last }} column ;;
    ADD LR4 LR4 {{ cr.blocks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channel_last }} channel ;;
    ADD LR2 LR2 {{ cr.batchstride }} ; INC LR1 1 ; BLT.S LR1 {{ cr.batch_last }} batch ;;
    HALT ;;
