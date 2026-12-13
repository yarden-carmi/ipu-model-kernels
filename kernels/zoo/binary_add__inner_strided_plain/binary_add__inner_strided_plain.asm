{% macro gather_first() %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
channel:
    SET LR3 CR0 ;;
column:
    SET LR7 LR6 ; SET LR8 CR0 ;;
block:
    SET LR1 LR7 ; SET LR4 {{ cr.minus_one }} ; SET LR5 LR3 ;;
    INC LR5 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    {{ gather_first() }}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR1 LR1 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ cr.block_limit }} gather ;;
    {{ gather_first() }}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; SET LR10 LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR10 LR10 {{ cr.duplicate }} ; ADD LR7 LR7 {{ cr.source_block }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 LR13 block ;;
    INC LR3 1 ; BLT.S LR3 LR12 column ;;
    ADD LR2 LR2 {{ cr.duplicate }} ; INC LR6 1 ; BLT.S LR6 LR11 channel ;;
    HALT ;;
