    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
column:
    SET LR3 LR1 ;;
    DEC LR3 4 ;;
    BGE.S LR3 CR0 left_ok ;;
    SET LR3 CR0 ;;
left_ok:
    SET LR4 LR1 ;;
    INC LR4 5 ;;
    BLT.S LR4 {{ cr.in0_d2 }} right_ok ;;
    SET LR4 {{ cr.in0_d2 }} ;;
right_ok:
    ADD LR3 LR3 LR3 ; ADD LR4 LR4 LR4 ; SET LR9 CR0 ;;
horizontal_half:
    ADD LR5 LR3 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR5 2 ;;
horizontal_loop:
    BGE.S LR5 LR4 horizontal_store ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 2 ;;
    BEQ CR0 CR0 horizontal_loop ;;
horizontal_store:
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.horizontal }} LR9 ;;
    INC LR9 1 ;;
    SET LR8 CR1 ;;
    INC LR8 1 ;;
    BLT.S LR9 LR8 horizontal_half ;;
    SET LR2 CR0 ;;
    SET LR11 CR0 ;;
    LD.MULT R0 LR11 {{ cr.horizontal }} ;;
    INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.horizontal }} ;;
    SET LR15 {{ cr.in0_d1 }} ;;
    DEC LR15 4 ;;
    SET LR12 CR1 ;;
    INC LR12 3 ;;
edge_pixel:
    SET LR6 LR2 ;;
    DEC LR6 4 ;;
    BGE.S LR6 CR0 top_ok ;;
    SET LR6 CR0 ;;
top_ok:
    SET LR7 LR2 ;;
    INC LR7 5 ;;
    BLT.S LR7 {{ cr.in0_d1 }} bottom_ok ;;
    SET LR7 {{ cr.in0_d1 }} ;;
bottom_ok:
    MULT.EE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    SET LR8 LR6 ; SET LR11 LR7 ;;
    DEC LR8 1 ; DEC LR11 2 ;;
window_y:
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR8 1 ; BLT.S LR8 LR11 window_y ;;
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ;;
    BEQ LR2 LR12 interior_start ;;
    BLT.S LR2 {{ cr.in0_d1 }} edge_pixel ;;
    BEQ CR0 CR0 pixels_done ;;

{# The full nine-lane window needs no clipping or per-pixel edge checks. #}
interior_start:
    SET LR8 CR0 ;;
interior_pixel:
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
{% for i in range(8) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR8 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ; DEC LR8 7 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR15 interior_pixel ;;
    BEQ CR0 CR0 edge_pixel ;;
{# A scalar in lane zero of each scratch row becomes one output lane.
   AGG uses the incremented index modulo 128; MULT reads the previous
   cyclic load while LD fetches the next row into the same slot. #}
{% macro gather(label, end, ds) %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR12 {{ cr.one }}.L ; LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ; INC LR13 1 ; INC LR12 1 ; BLT.S LR13 {{ end }} {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ;;
{% endmacro %}
pixels_done:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; DEC LR12 1 ; INC LR15 126 ;;
{{ gather('gather_full', 'LR15', cr.valid) }}
{{ gather('gather_tail', cr.gather_end, cr.tail) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.in0_d2 }} column ;;
    HALT ;;
