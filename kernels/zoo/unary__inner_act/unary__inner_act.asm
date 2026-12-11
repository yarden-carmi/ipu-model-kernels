{% macro height_block(n, end, label, ds) %}
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    DEC LR7 1 ;;
{% if n > 1 %}
{{ label }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.stride }} ; INC LR7 1 ; BLT.S LR7 {{ end }} {{ label }} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR7 1 ; INC LR2 1 ; ADD LR6 LR6 {{ cr.stride }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ;;
plane:
    SET LR5 LR1 ; SET LR12 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
column:
    ADD LR6 LR5 LR3 ;;
{% if out0_d2 // 128 %}
    SET LR8 CR0 ;;
height_blocks:
    {{ height_block(128, 'LR13', 'height_full', cr.full) }}
    INC LR8 1 ; BLT.S LR8 LR14 height_blocks ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ height_block(out0_d2 % 128, cr.tail_end, 'height_tail', cr.tail) }}
{% endif %}
    INC LR4 1 ; INC LR9 1 ; BLT.S LR4 {{ cr.last_lane }} lane_ok ;;
    SET LR4 CR0 ; INC LR3 1 ;;
lane_ok:
    BLT.S LR9 {{ cr.width_end }} column ;;
    ADD LR5 LR5 {{ cr.batch_step }} ; INC LR12 1 ; BLT.S LR12 LR15 batch ;;
    ADD LR1 LR1 {{ cr.plane_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.plane_end }} plane ;;
    HALT ;;
