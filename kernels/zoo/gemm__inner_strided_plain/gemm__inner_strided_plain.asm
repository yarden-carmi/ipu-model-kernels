    SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    SET LR2 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR3 CR0 ;;
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR13 CR0 ;;
{% if out0_d1 % 128 %}
    SET LR15 CR0 ;;
    INC LR15 127 ;;
{% endif %}
tile:
{% if out0_d1 % 128 %}
    SET LR11 LR14 ;;
    DEC LR11 1 ;;
    BNE LR13 LR11 tile_full ;;
    SET LR15 CR0 ;;
    INC LR15 {{ (out0_d1 - 1) % 128 }} ;;
tile_full:
{% endif %}
    SET LR6 LR1 ;;
    ADD LR6 LR6 LR5 ; SET LR7 LR4 ;;
    LD.MULT R0 LR7 {{ cr.w }} ;;
    INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
token:
    SET LR9 LR6 ; SET LR10 LR7 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR11 1 ;;
{% if in0_d1 > 1 %}
head:
    LD.MULT R0 LR10 {{ cr.w }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.heads }} head ;;
{% endif %}
    LD.MULT R0 LR10 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ;;
    ADD LR6 LR6 {{ cr.rows }} ; INC LR8 1 ; BLT.S LR8 LR15 token ;;
{% if out0_d1 % 128 %}
    SET LR11 LR14 ;;
    DEC LR11 1 ;;
    BEQ LR13 LR11 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR5 LR5 {{ cr.step }} ; INC LR13 1 ;;
{% if out0_d1 % 128 %}
    B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR5 LR5 {{ cr.step }} ; INC LR13 1 ;;
stored:
{% endif %}
    INC LR2 1 ; BLT.S LR13 LR14 tile ;;
    ADD LR4 LR4 {{ cr.wstride }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channels }} channel ;;
    ADD LR1 LR1 {{ cr.batchstride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
