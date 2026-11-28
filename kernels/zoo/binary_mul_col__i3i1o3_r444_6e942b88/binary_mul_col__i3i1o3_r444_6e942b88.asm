{% macro chunk() %}
    MULT.RC.VE LR9 LR2 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD0 1 ;;
    ADDBI LRD0 7 ; INC LR7 1 ; BEQ LR7 {{ cr.chunks }} channel_done ;;
{% endmacro %}
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
height:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
row:
    SET LR0 {{ cr.map_low }} ; SET LR1 {{ cr.map_high }} ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR9 ;;
channel:
    SET LR7 CR1 ;;
{% for i in range(8) %}
    {{ chunk() }}
{% endfor %}
channel_done:
    INC LR4 1 ; INC LR5 1 ; INC.MODP2 LR2 CR1 7 ;;
    BEQ LR4 {{ cr.inner }} last_row ;;
    BNE LR2 CR0 scale_ready ;;
    INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
scale_ready:
    BLT.S LR5 {{ cr.pack }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.height }} height ;;
    HALT ;;
