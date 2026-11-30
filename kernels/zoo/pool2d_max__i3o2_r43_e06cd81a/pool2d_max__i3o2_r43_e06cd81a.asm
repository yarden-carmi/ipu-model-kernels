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
    # Horizontal bounds are invariant across all input rows for this pixel.
    ADD LR11 LR2 {{ cr.five }} ;;
    BLT.S LR11 {{ cr.width }} end_ok ;;
    SET LR11 {{ cr.width }} ;;
end_ok:
    BLT.S LR2 {{ cr.four }} start_zero ;;
    SET LR12 LR2 ;;
    DEC LR12 {{ padding }} ;;
    SUB LR11 LR11 LR12 ;;
start_zero:
    SET LR12 LR11 ; SET LR10 CR0 ;;
    INC LR10 {{ k }} ;;
    BNE LR12 LR10 vertical_split ;;
    # A k-lane window fits whenever its last lane is below segment.
    INC LR10 {{ in0_d3 - 2 * k + 1 }} ;;
    BGE.S LR4 LR10 vertical_split ;;
vertical_contiguous:
    ADD LR15 LR9 LR3 ; INC LR9 8 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.ds9 }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR5 {{ cr.ds9 }}.L ; BGE.S LR8 LR9 vertical_contiguous ;;
    B pixel_done ;;
vertical_split:
    ADD LR15 LR9 LR3 ; SET LR10 LR4 ; SET LR11 LR12 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
{% macro sample(i) %}
sample_next{{ i }}:
{% if i == k - 1 %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR5 {{ cr.one }}.L ;;
{% else %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR5 {{ cr.one }}.L ; DEC LR11 1 ;;
    INC LR10 1 ; BEQ LR11 CR0 horizontal_done ;;
    BNE LR10 {{ cr.segment }} sample_next{{ i + 1 }} ;;
    SET LR10 {{ cr.block }} ; INC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
{% endif %}
{% endmacro %}
{% for i in range(k) %}
    {{ sample(i) }}
{% endfor %}
horizontal_done:
    INC LR9 8 ;;
    BGE.S LR8 LR9 vertical_split ;;
pixel_done:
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
