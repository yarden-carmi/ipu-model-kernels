    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 {{ cr.batchcount }} ;;
    DEC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ;;
batch:
    SET LR9 {{ cr.positions }} ; SET LR12 CR0 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ; SET LR4 LR12 ;;
    SET LR7 {{ cr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if k % 128 == 0 %}
    SET LR7 CR0 ;;
chunk:
    SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR3 1 ;;
lane_block:
{% for i in range(32) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 {% if loop.last %}; BLT.S LR4 {{ cr.chunks }}.H lane_block{% endif %} ;;
{% endfor %}
    INC LR7 1 ; BLT.S LR7 LR8 chunk ;;
    SET LR4 CR0 ; B dot_done ;;
{% else %}
    INC LR7 1 ;;
dot:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR4 LR15 nowrap ;;
    SET LR4 CR0 ; INC LR3 1 ;;
nowrap:
    DEC LR7 1 ; BEQ LR7 CR0 dot_done ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
{% endif %}
dot_done:
    INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    SET LR1 LR3 ; SET LR12 LR4 ; DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
    ADD LR1 LR1 {{ cr.batchpad }} ; SET LR12 CR0 ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
