{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.lanes ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}

{% macro output_block(b) %}
    # Two constant digits for the bias, followed by [ky][kx][ci][digit].
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ; SET LR6 LR2 ; SET LR13 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
ky_{{ b }}:
    BLT.S LR6 CR0 skip_row_{{ b }} ;;
    BGE.S LR6 {{ cr.input_size }}.L skip_row_{{ b }} ;;
    SET LR10 LR6 ; SET LR12 CR0 ;;
    {% if in0_d2 > 128 %}
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR6 LR11 lane_ready_{{ b }} ;;
    DEC LR10 128 ; SET LR12 CR1 ;;
lane_ready_{{ b }}:
    {% endif %}
    SET LR7 LR3 ; SET LR8 LR4 ; SET LR14 CR0 ;;
kx_{{ b }}:
    BLT.S LR7 CR0 skip_tap_{{ b }} ;;
    BGE.S LR7 {{ cr.input_size }}.H skip_tap_{{ b }} ;;
    ADD LR9 LR8 LR12 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    ADD LR11 LR9 {{ cr.last_channel }} ;;
channel_{{ b }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ; INC LR9 {{ (in0_d2 + 127) // 128 }} ; BLT.S LR9 LR11 channel_{{ b }} ;;
    DEC LR5 1 ; B next_tap_{{ b }} ;;
skip_tap_{{ b }}:
    ADD LR5 LR5 {{ cr.channel_rows }}.H ;;
next_tap_{{ b }}:
    INC LR7 1 ; INC LR14 1 ; ADD LR8 LR8 {{ cr.column_rows }}.L ; BLT.S LR14 {{ cr.tap_last }}.H kx_{{ b }} ;;
    B next_row_{{ b }} ;;
skip_row_{{ b }}:
    ADD LR5 LR5 {{ cr.weight_row }} ;;
next_row_{{ b }}:
    INC LR6 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.tap_last }}.L ky_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.lanes }}.{{ 'H' if b == ob - 1 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.origin }} ;;
out_y:
    SET LR3 {{ cr.origin }} ; SET LR4 LR15 ;;
out_x:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for b in range(ob) %}{{ output_block(b) }}{% endfor %}
    INC LR3 {{ stride }} ; ADD LR4 LR4 {{ cr.column_rows }}.H ; BLT.S LR3 {{ cr.output_last }}.H out_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_last }}.L out_y ;;
    HALT ;;
