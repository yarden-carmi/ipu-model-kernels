{# Gather a spatial tile directly into R_ACC, without rounding between products. #}
{% macro gather(next_pixel) %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; INC LR5 1 ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ;;
    MULT.RC.VE LR1 LR2 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.single }}.L ; {% if next_pixel %}ADD LR3 LR3 {{ cr.blocks }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR5 LR6 pixel ; {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR1 128 ; INC LR14 128 ; SET LR6 CR0 ;;
    INC LR14 128 ; SET LR4 CR0 ;;
    INC LR6 126 ;;
    DEC LR4 1 ; SET LR10 CR0 ;;
    SET LR11 LR4 ;;
batch:
    SET LR8 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
channel:
    LD.MULT.CYCLIC LR8 {{ cr.c0 }} LR0 ; ADD LR3 LR10 LR12 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.c1 }} LR14 ;;
    LD.MULT R1 LR8 {{ cr.c3 }} ;;
tile:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR5 LR11 ;;
pixel:
    {{ gather(true) }}
    {{ gather(false) }}
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR7 1 ; ADD LR3 LR3 {{ cr.blocks }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR7 LR9 tile ;;
    INC.MODP2 LR2 CR1 7 ; INC LR8 1 ;;
    BNE LR2 CR0 channel_check ;;
    INC LR12 1 ;;
channel_check:
    BLT.S LR8 {{ cr.channels }} channel ;;
    ADD LR10 LR10 LR13 ; DEC LR15 1 ; BLT.S CR1 LR15 batch ;;
    HALT ;;
