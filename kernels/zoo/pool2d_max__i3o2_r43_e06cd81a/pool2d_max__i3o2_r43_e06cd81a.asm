    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ (k - padding - 1) * 8 }} ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
pixel:
    ADD LR15 LR7 LR3 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR5 {{ cr.one }}.L ;;
    SET LR9 LR7 ;;
vertical:
    ADD LR15 LR9 LR3 ; SET LR10 LR4 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    ADD LR11 LR2 {{ cr.five }} ;;
    BLT.S LR11 {{ cr.width }} end_ok ;;
    SET LR11 {{ cr.width }} ;;
end_ok:
    BLT.S LR2 {{ cr.four }} start_zero ;;
    SET LR12 LR2 ;;
    DEC LR12 {{ padding }} ;;
    SUB LR11 LR11 LR12 ;;
start_zero:
    SET LR12 CR0 ;;
    INC LR12 {{ k }} ;;
    BNE LR11 LR12 horizontal ;;
    INC LR12 {{ 28 - 2 * k + 1 }} ;;
    BGE.S LR10 LR12 horizontal ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.ds9 }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR5 {{ cr.ds9 }}.L ; B horizontal_done ;;
horizontal:
{% macro sample(i) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR5 {{ cr.one }}.L ;;
    INC LR10 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 horizontal_done ;;
    BNE LR10 {{ cr.segment }} sample_next{{ i }} ;;
    SET LR10 {{ cr.block }} ; INC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
sample_next{{ i }}:
    NOP ;;
{% endmacro %}
{% for i in range(k) %}
    {{ sample(i) }}
{% endfor %}
horizontal_done:
    INC LR9 8 ;;
    BGE.S LR8 LR9 vertical ;;
    INC LR2 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.block }} store_full ;;
    BEQ LR2 LR14 store_last ;;
next_pixel:
    BGE.S {{ cr.four }} LR2 pixel ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.segment }} pixel ;;
    SET LR4 CR0 ; INC LR3 1 ; B pixel ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; SET LR5 CR0 ;;
    BEQ LR2 LR14 next_row ;;
    B next_pixel ;;
store_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
next_row:
    INC LR1 1 ;;
    BGE.S {{ cr.four }} LR1 no_start_inc ;;
    INC LR7 8 ;;
no_start_inc:
    BGE.S LR1 {{ cr.end_limit }} no_end_inc ;;
    INC LR8 8 ;;
no_end_inc:
    BLT.S LR1 LR13 row ;;
    HALT ;;
