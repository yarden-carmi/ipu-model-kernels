{# Dot products retain the handed K-lane input and accumulate directly into
   the M-lane output; each output channel has a contiguous weight panel. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR0 1 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
tile:
    INC LR0 1 ;;
    SET LR5 CR0 ; SET LR6 LR1 ;;
pixel:
    SET LR8 LR6 ; SET LR9 LR7 ; SET LR10 CR0 ;;
{% if (k + 127) // 128 <= 32 %}
    DEC LR8 1 ; DEC LR9 1 ;;
    LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 1 ;;
{% for i in range((k + 127) // 128) %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if i == 0 %}.FIRST{% endif %} LR5 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 1 ;;
{% endif %}
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} more_chunk ;;
    B pixel_done ;;
more_chunk:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} more_chunk ;;
{% endif %}
pixel_done:
    SET LR7 LR9 ; INC LR5 1 ; INC LR4 1 ;;
{% if (k + 127) // 128 <= 32 %}
    INC LR7 1 ;;
{% endif %}
    BEQ LR4 {{ cr.m }} store_tail ;;
    BLT.S LR5 {{ cr.limit }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR3 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.n }} channel ;;
    HALT ;;
