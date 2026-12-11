# Gather directly from the dense [C,W,H] stream. A width step adds
# hout to the source address; a height step advances the run base by 1.
# LR1:LR2 is the H-run base (row:lane), LR3:LR4 the current source.
# LR5:LR6 is the output cursor, LR7/LR8/LR9 count W/H/packed slots.
{% macro move() %}
MULT.EE LR4 CR1 0 LR0 {{ cr.full_single }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full_single }}.H
{% endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR10 {{ cr.channels }} ; SET LR13 CR0 ;;
    INC LR13 9 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
channel:
    SET LR8 {{ cr.hout }} ;;
group:
    SET LR9 LR13 ; SET LR6 CR0 ; ADD LR12 LR5 {{ cr.group_rows }} ;;
height:
    SET LR3 LR1 ; SET LR4 LR2 ; SET LR7 {{ cr.wout }} ;;
room:
    BEQ LR6 LR14 full_row ;;
load:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
gather:
    {{ move() }} ; DEC LR7 1 ; BEQ LR7 CR1 width_end ;;
    INC LR6 1 ; ADD LR3 LR3 {{ cr.src_rows }} ; ADD LR4 LR4 {{ cr.src_lanes }} ;;
    BLT.S LR4 LR14 room ;;
    SUB LR4 LR4 LR14 ; INC LR3 1 ; BEQ CR0 CR0 room ;;
full_row:
    {{ store(cr.full_single ~ '.L') }} ; SET LR6 CR0 ;;
    INC LR5 1 ; BEQ CR0 CR0 load ;;
width_end:
    DEC LR8 1 ; DEC LR9 1 ; BEQ LR8 CR1 last_group ;;
    INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 height_advanced ;;
    INC LR1 1 ;;
height_advanced:
    BNE LR9 CR0 next_height ;;
    {{ store(cr.tails ~ '.L') }} ;;
    INC LR5 1 ; BEQ CR0 CR0 group ;;
next_height:
    INC LR6 1 ; BEQ CR0 CR0 height ;;
last_group:
    {{ store(cr.tails ~ '.H') }} ;;
    INC LR5 1 ;;
    BEQ LR5 LR12 channel_end ;;
    MULT.EE LR4 CR0 0 LR0 {{ cr.full_single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pad:
    {{ store(cr.full_single ~ '.L') }} ;;
    INC LR5 1 ;;
    BNE LR5 LR12 pad ;;
channel_end:
    DEC LR10 1 ; BEQ LR10 CR1 done ;;
    SET LR1 LR3 ; SET LR2 LR4 ;;
    INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 channel ;;
    INC LR1 1 ; BEQ CR0 CR0 channel ;;
done:
    HALT ;;
