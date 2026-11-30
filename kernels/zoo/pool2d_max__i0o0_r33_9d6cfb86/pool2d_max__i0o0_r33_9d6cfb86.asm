{#- Reduce one spatial window with all channels in parallel. -#}
{% macro reduce(op) %}MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ op }}{% endmacro %}
{% macro fast_pixel(offset, op) %}
    LD.MULT R0 {{ offset }} {{ cr.in0 }} ;;
    {{ reduce(op) }} ;;
{% endmacro %}
{% macro sep_window(axis, src, advance) %}
    BGE.S LR11 LR10 sep_{{ axis }}_single ; LD.MULT.CYCLIC LR12 {{ src }} LR0 ;;
    # Subsequent loads see the updated pointer; the loop branch sees the old index.
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR12 {{ src }} LR0 ; {{ advance }} ; INC LR11 1 ;;
    BGE.S LR11 LR10 sep_{{ axis }}_last ;;
sep_{{ axis }}_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT.CYCLIC LR12 {{ src }} LR0 ; {{ advance }} ; INC LR11 1 ; BLT.S LR11 LR14 sep_{{ axis }}_loop ;;
sep_{{ axis }}_last:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; B sep_{{ axis }}_store ;;
sep_{{ axis }}_single:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR0 CR0 ;;
    INC LR0 9 ;;
    BNE {{ cr.k }} LR0 not_separable ;;
    BNE {{ cr.stride }} CR1 not_separable ;;
    SET LR0 CR0 ;;
    INC LR0 4 ;;
    BNE {{ cr.padding }} LR0 not_separable ;;
    BNE {{ cr.in0_d1 }} {{ cr.out0_d1 }} not_separable ;;
    BNE {{ cr.in0_d2 }} {{ cr.out0_d2 }} not_separable ;;
    BEQ CR0 CR0 separable ;;
not_separable:
    SET LR0 CR0 ;;
    INC LR0 2 ;;
    BNE {{ cr.k }} LR0 general ;;
    BNE {{ cr.stride }} LR0 general ;;
    BNE {{ cr.padding }} CR0 general ;;
    SET LR0 CR0 ; SET LR8 CR0 ;;
fast_batch:
    SET LR5 CR0 ; SET LR8 LR1 ;;
fast_y:
    SET LR6 CR0 ; SET LR10 LR8 ; ADD LR11 LR8 {{ cr.in0_d2 }} ;;
fast_x:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    {{ reduce('.FIRST') }} ; INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    {{ reduce('') }} ; INC LR10 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {{ reduce('') }} ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {{ reduce('') }} ; INC LR11 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d2 }} fast_x ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.vertical_step }} ;;
    BLT.S LR5 {{ cr.out0_d1 }} fast_y ;;
    INC LR2 1 ; ADD LR1 LR1 LR15 ;;
    BLT.S LR2 CR1 fast_batch ;;
    HALT ;;
general:
    SET LR0 CR0 ;;
batch:
    SUB LR3 LR0 {{ cr.padding }} ; SET LR5 CR0 ; SET LR8 LR1 ;;
out_y:
    SUB LR4 LR0 {{ cr.padding }} ; SET LR6 CR0 ;;
out_x:
    SET LR13 {{ cr.k }} ;;
    DEC LR13 9 ;;
    BNE LR13 CR0 general_pixel ;;
    BLT.S LR3 CR0 general_pixel ;;
    BLT.S LR4 CR0 general_pixel ;;
    ADD LR13 LR3 {{ cr.k }} ; ADD LR14 LR4 {{ cr.k }} ;;
    BGE.S LR13 {{ cr.in0_d1 }} check_y_edge ;;
    BEQ CR0 CR0 check_x_edge ;;
check_y_edge:
    BNE LR13 {{ cr.in0_d1 }} general_pixel ;;
check_x_edge:
    BGE.S LR14 {{ cr.in0_d2 }} check_x_equal ;;
    BEQ CR0 CR0 interior ;;
check_x_equal:
    BNE LR14 {{ cr.in0_d2 }} general_pixel ;;
interior:
    ADD LR12 LR8 LR4 ;;
    DEC LR12 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR12 1 ;;
{% for y in range(9) %}
{% for x in range(9) %}
{% if y == 8 and x == 8 %}
    {{ reduce('') }} ;;
{% else %}
    {{ reduce('.FIRST' if y == 0 and x == 0 else '') }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; {% if x == 8 %}ADD LR12 LR12 LR15{% else %}INC LR12 1{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    BEQ CR0 CR0 pixel_done ;;
general_pixel:
    ADD LR13 LR3 {{ cr.k }} ; ADD LR14 LR4 {{ cr.k }} ;;
    BLT.S LR13 {{ cr.in0_d1 }} y_end ;;
    SET LR13 {{ cr.in0_d1 }} ;;
y_end:
    BLT.S LR14 {{ cr.in0_d2 }} x_end ;;
    SET LR14 {{ cr.in0_d2 }} ;;
x_end:
    DEC LR14 1 ;;
    SET LR9 LR3 ; SET LR10 LR8 ; SET LR11 LR4 ;;
    BGE.S LR11 CR0 clip_top ;;
    SET LR11 CR0 ;;
clip_top:
    BGE.S LR9 CR0 seed ;;
    INC LR9 1 ; ADD LR10 LR10 {{ cr.in0_d2 }} ; BEQ LR0 CR0 clip_top ;;
seed:
    # Seed from the first real pixel so padding never wins a signed maximum.
    ADD LR12 LR10 LR11 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ reduce('.FIRST') }} ;;
window_y:
    SET LR11 LR4 ;;
    BGE.S LR11 CR0 window_x_start ;;
    SET LR11 CR0 ;;
window_x_start:
    ADD LR12 LR10 LR11 ;;
    DEC LR12 1 ;;
window_x:
    LD.MULT R0 LR12 {{ cr.in0 }} ; {{ reduce('') }} ; INC LR11 1 ; INC LR12 1 ; BLT.S LR11 LR14 window_x ;;
    INC LR9 1 ; ADD LR10 LR10 {{ cr.in0_d2 }} ;;
    BLT.S LR9 LR13 window_y ;;
    {{ reduce('') }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
pixel_done:
    INC LR7 1 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.stride }} ;;
    BLT.S LR6 {{ cr.out0_d2 }} out_x ;;
    INC LR5 1 ; ADD LR3 LR3 {{ cr.stride }} ; ADD LR8 LR8 {{ cr.vertical_step }} ;;
    BLT.S LR5 {{ cr.out0_d1 }} out_y ;;
    INC LR2 1 ; ADD LR1 LR1 LR15 ;;
    BLT.S LR2 CR1 batch ;;
    HALT ;;
separable:
    # First compute horizontal maxima into scratch in the input format.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ;;
sep_h_y:
    SET LR6 CR0 ;;
sep_h_x:
    SET LR9 LR6 ;;
    DEC LR9 4 ;;
    BGE.S LR9 CR0 sep_h_left ;;
    SET LR9 CR0 ;;
sep_h_left:
    SET LR10 LR6 ;;
    INC LR10 5 ;;
    BLT.S LR10 {{ cr.in0_d2 }} sep_h_right ;;
    SET LR10 {{ cr.in0_d2 }} ;;
sep_h_right:
    DEC LR10 1 ; ADD LR12 LR5 LR9 ; SET LR11 LR9 ;;
    SET LR14 LR10 ;;
    DEC LR14 1 ;;
    {{ sep_window('h', cr.in0, 'INC LR12 1') }}
sep_h_store:
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR7 ;;
    INC LR7 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d2 }} sep_h_x ;;
    ADD LR5 LR5 {{ cr.in0_d2 }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d1 }} sep_h_y ;;
    # Then reduce vertically from scratch.
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR5 CR0 ;;
sep_v_y:
    SET LR9 LR2 ;;
    DEC LR9 4 ;;
    BGE.S LR9 CR0 sep_v_top ;;
    SET LR9 CR0 ;;
sep_v_top:
    SET LR10 LR2 ;;
    INC LR10 5 ;;
    BLT.S LR10 {{ cr.in0_d1 }} sep_v_bottom ;;
    SET LR10 {{ cr.in0_d1 }} ;;
sep_v_bottom:
    DEC LR10 1 ; SET LR6 CR0 ;;
    SET LR14 LR10 ;;
    DEC LR14 1 ;;
sep_v_x:
    ADD LR12 LR5 LR6 ; SET LR11 LR9 ;;
    {{ sep_window('v', cr.tmp, 'ADD LR12 LR12 ' ~ cr.in0_d2) }}
sep_v_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d2 }} sep_v_x ;;
    # The next window advances its top only if this window was not top-clipped.
    SET LR13 LR2 ; INC LR2 1 ;;
    DEC LR13 4 ;;
    BLT.S LR13 CR0 sep_v_next ;;
    ADD LR5 LR5 {{ cr.in0_d2 }} ;;
sep_v_next:
    BLT.S LR2 {{ cr.out0_d1 }} sep_v_y ;;
    HALT ;;
