{% macro row(ds) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR1 LR11 ;;
channel:
    SET LR4 LR1 ; SET LR6 LR7 ; SET LR8 CR0 ;;
height:
    SET LR9 CR0 ;;
{% if (in0_d3 + 127) // 128 > 1 %}
chunk:
    INC LR9 1 ;;
    BGE.S LR9 {{ cr.chunks }} last_chunk ;;
    {{ row(cr.full ~ '.L') }}
    B chunk ;;
last_chunk:
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    SUB LR4 LR4 {{ cr.chunks }} ; ADD LR6 LR6 {{ cr.step }} ;;
    ADD LR4 LR4 {{ cr.hstep }} ;;
normalize_height:
    BLT.S LR6 {{ cr.in0_d2 }} height_done ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; SUB LR4 LR4 {{ cr.wrap }} ;;
    B normalize_height ;;
height_done:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d2 }} height ;;
    ADD LR1 LR1 {{ cr.rowstep }} ; INC LR7 1 ; INC LR3 1 ;;
    BLT.S LR7 {{ cr.in0_d2 }} channel_check ;;
    SUB LR7 LR7 {{ cr.in0_d2 }} ; SUB LR1 LR1 {{ cr.wrap }} ;;
channel_check:
    BLT.S LR3 {{ cr.step }} channel ;;
    ADD LR11 LR11 {{ cr.inner }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.outer }} batch ;;
    HALT ;;
