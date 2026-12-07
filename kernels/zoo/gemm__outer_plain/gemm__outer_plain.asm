    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR6 CR1 ; SET LR9 CR0 ;;
channel:
    SET LR8 LR12 ; SET LR14 CR0 ;;
tile:
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 LR6 ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; INC LR7 1 ;;
block:
    LD.MULT R0 LR7 {{ cr.w }} ; ADD LR4 LR8 LR5 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for row in range(4) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for x in range(out0_d3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR3 1 ; ADD LR4 LR4 {{ cr.pitch }}{% if x < out0_d3 - 1 %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR5 1 ; INC LR7 1 ; BLT.S LR5 LR15 block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR8 LR8 {{ cr.tilepitch }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.tiles }} tile ;;
    ADD LR6 LR6 {{ cr.wrows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.nc }} channel ;;
    ADD LR12 LR12 {{ cr.batchpitch }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
