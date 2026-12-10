    SET LR1 CR0 ; SET LR10 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR7 CR0 ; SET LR8 LR10 ;;
row:
    SET LR9 LR8 ; SET LR12 CR0 ;;
block:
    SET LR4 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    DEC LR4 1 ;;
gather:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR12 1 ; ADD LR9 LR9 {{ cr.step }} ;;
{% if out0_d2 % 128 %}
    BEQ LR4 {{ cr.last_lane }} gathered ;;
    BEQ LR12 LR14 gathered ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; BEQ LR0 LR0 gather ;;
{% else %}
    LD.MULT R0 LR9 {{ cr.in1 }} ; BLT.S LR4 {{ cr.last_lane }} gather ;;
{% endif %}
gathered:
{% if out0_d2 % 128 %}
    BEQ LR12 LR14 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ LR0 LR0 stored ;;
last_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR1 1 ; BLT.S LR12 LR14 block ;;
    INC LR11 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.lane_limit }} next_group ;;
continue_row:
    BLT.S LR11 LR15 row ;;
    ADD LR10 LR10 LR13 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
next_group:
    SET LR7 CR0 ; INC LR8 1 ; BEQ LR0 LR0 continue_row ;;
