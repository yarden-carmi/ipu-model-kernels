{% macro store(ds) %}
    LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR15 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    SET LR13 LR15 ;;
    DEC LR13 1 ;;
channel:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR1 ;;
width_loop:
    SET LR10 LR8 ; SET LR14 CR0 ;;
tile:
    SET LR11 CR0 ; SET LR12 LR10 ;;
    DEC LR11 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
height_loop:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; ADD LR12 LR12 {{ cr.chunks }} ; INC LR11 1 ; INC LR14 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    BEQ LR14 {{ cr.height }} last_tile ;;
    BLT.S LR11 LR13 height_loop ;;
    {{ store(cr.tails ~ '.L') }}
    SET LR10 LR12 ; BEQ LR0 LR0 tile ;;
last_tile:
    {{ store(cr.tails ~ '.H') }}
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 LR15 width_continue ;;
    SET LR7 CR0 ; INC LR8 1 ;;
width_continue:
    BLT.S LR6 {{ cr.width }} width_loop ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.channels }} channel ;;
    HALT ;;
