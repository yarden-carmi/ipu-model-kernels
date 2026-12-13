    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 {{ cr.batchcount }} ;;
    DEC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ;;
batch:
    SET LR9 {{ cr.positions }} ; SET LR12 CR0 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ; SET LR4 LR12 ;;
    SET LR7 {{ lr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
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
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 {% if loop.last %}; BLT.S LR4 {{ cr.chunks }}.H lane_block{% endif %} ;;
{% endfor %}
    INC LR7 1 ; BLT.S LR7 LR8 chunk ;;
    SET LR4 CR0 ; B dot_done ;;
{% else %}
    INC LR7 1 ;;
dot:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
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
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.low }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.low }} LR6 ;;
    SET LR1 LR3 ; SET LR12 LR4 ; DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
    SET LR12 CR0 ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR14 CR0 ; SET LR1 {{ lr.nvalue }} ;;
    INC LR14 {{ (out0_d1 + 127) // 128 }} ;;
    SET LR10 {{ cr.batchcount }} ;;
transpose_batch:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
transpose_channel:
    ADD LR6 LR8 LR12 ; SET LR7 CR0 ;;
transpose_block:
    SET LR3 LR6 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 127 ;;
{% if out0_d1 % 128 %}
    INC LR7 1 ;;
    BLT.S LR7 LR14 transpose_rows ;;
    SET LR9 CR0 ;;
    INC LR9 {{ (out0_d1 - 1) % 128 }} ;;
{% else %}
    INC LR7 1 ;;
{% endif %}
transpose_rows:
    {# The consumer requires position lanes; gather both precision planes. #}
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR3 {{ cr.low }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR5 {{ cr.transpose_ds }}.L ; ADD LR3 LR3 {{ cr.tiles }} ; BLT.S LR5 LR9 transpose_more ;;
    B transpose_store ;;
transpose_more:
    INC LR5 1 ; B transpose_rows ;;
transpose_store:
{% if out0_d1 % 128 %}
    BEQ LR7 LR14 transpose_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B transpose_next ;;
{% if out0_d1 % 128 %}
transpose_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
transpose_next:
    INC LR2 1 ; SET LR6 LR3 ; BLT.S LR7 LR14 transpose_block ;;
    INC LR11 1 ; INC LR13 1 ;;
    BEQ LR13 LR1 transpose_batch_end ;;
    BLT.S LR11 LR15 transpose_channel ;;
    SET LR11 CR0 ; INC LR12 1 ;;
    B transpose_channel ;;
transpose_batch_end:
    SUB LR8 LR3 LR12 ; DEC LR10 1 ;;
    BNE LR10 CR0 transpose_batch ;;
    HALT ;;
