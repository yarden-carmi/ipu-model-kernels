{% macro element() %}
    MULT.EE LR0 CR1 0 LR2 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
    MULT.EE LR1 CR1 0 LR2 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
    INC LR0 1 ; INC LR1 1 ; ADD LR3 LR3 {{ cr.out0_d0 }} ;;
{% endmacro %}
// LR13/LR14 are the first rows for the current position and channel block.
position:
    SET LR7 CR0 ; SET LR12 CR0 ;;
group:
    MULT.VE LR2 CR0 0 LR2 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR5 LR13 ; SET LR6 LR14 ; SET LR10 CR0 ;;
phase:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in1 }} ;;
    SET LR0 LR12 ; ADD LR1 LR12 {{ cr.lane_count }} ; SET LR3 LR10 ;;
{% for i in range(8) %}{{ element() }}{% endfor %}
    ADD LR5 LR5 {{ cr.blocks }} ; ADD LR6 LR6 {{ cr.phase_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d0 }} phase ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ; INC LR12 8 ;;
    BEQ LR7 {{ cr.groups }} next_position ;;
    BLT.S LR12 {{ cr.lane_count }} group ;;
    SET LR12 CR0 ; INC LR13 1 ; INC LR14 1 ;;
    BEQ CR0 CR0 group ;;
next_position:
    INC LR9 1 ; ADD LR13 LR13 LR15 ; ADD LR14 LR14 {{ cr.blocks }} ;;
    // Undo the block advances made while walking the channel groups.
    SUB LR13 LR13 {{ cr.blocks }} ; SUB LR14 LR14 {{ cr.blocks }} ;;
    INC LR13 1 ; INC LR14 1 ;;
    BLT.S LR9 {{ cr.out0_d1 }} position ;;
    HALT ;;
