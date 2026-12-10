{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 LR15 ; SET LR8 LR12 ; SET LR9 LR11 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; DEC LR8 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    BEQ LR8 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; INC LR7 1 ; DEC LR8 1 ; ADD LR9 LR9 {{ cr.strides }}.H ; BNE LR8 CR1 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; INC LR7 1 ; INC LR5 1 ; INC LR11 1 ;;
    {% if half == 'L' %} DEC LR10 1 ; B more_dispatch {% else %} B segment_done {% endif %} ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR1 CR0 ;;
group:
    SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ; SET LR15 CR0 ;;
row:
    SET LR13 LR2 ; SET LR14 {{ cr.n }} ;;
segment:
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    SUB LR12 LR12 LR15 ;;
    BLE.S LR12 LR14 segment_ready ;;
    SET LR12 LR14 ;;
segment_ready:
    SET LR11 LR13 ; SET LR10 {{ cr.strides }}.L ;;
    BEQ LR10 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_dispatch:
    BEQ LR10 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
segment_done:
    ADD LR15 LR15 LR12 ; SUB LR14 LR14 LR12 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    BNE LR15 LR8 segment_not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR15 CR0 ;;
    INC LR6 1 ;;
segment_not_full:
    BEQ LR14 CR0 row_done ;;
    SUB LR5 LR5 {{ cr.strides }}.L ; SET LR8 LR12 ;;
advance:
    ADD LR13 LR13 {{ cr.strides }}.H ; DEC LR8 1 ; BNE LR8 CR1 advance ;;
    B segment ;;
row_done:
    SUB LR5 LR5 {{ cr.strides }}.L ; ADD LR1 LR1 {{ cr.row_advance }}.H ; DEC LR4 1 ;;
row_normalize:
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR1 LR8 row_normalized ;;
    DEC LR1 128 ; INC LR5 1 ; B row_normalize ;;
row_normalized:
    BEQ LR4 CR0 final_group ;;
    SET LR8 LR4 ; SET LR9 CR0 ;;
    INC LR9 4 ;;
mod_remaining:
    BLT.S LR8 LR9 mod_compare ;;
    DEC LR8 4 ; B mod_remaining ;;
mod_compare:
    BNE LR8 {{ cr.row_advance }}.L row ;;
    BEQ LR15 CR0 full_skip ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
full_skip:
    SET LR8 CR0 ; SET LR15 CR0 ;;
{% for i in range(7) %}
    BEQ LR8 CR0 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR8 1 ;;
{% endfor %}
    B row ;;
final_group:
    BEQ LR15 CR0 final_skip ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
final_skip:
    SET LR8 CR0 ;;
    BEQ LR8 CR0 final_pad_done ;;
final_pad:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR8 1 ; BNE LR8 CR1 final_pad ;;
final_pad_done:
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    BNE LR2 {{ cr.rhs_end }} group ;;
    HALT ;;
