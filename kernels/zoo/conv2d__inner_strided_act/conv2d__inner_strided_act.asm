{% set pitch = (in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set extra = (9 * out0_d3 + 127) // 128 - (((out0_d2 - 1) % 9 + 1) * out0_d3 + 127) // 128 %}

{# Transpose the original two-digit broadcast MAC: each coefficient row
   now dots one horizontal window into a lane of a packed spatial row. #}
{% macro tap(ky) %}
{% if padding %}
    BLT.S LR3 CR0 skip_{{ky}} ;;
    BGE.S LR3 {{ cr.bounds }}.H skip_{{ky}} ;;
    BNE LR8 {{ cr.widths }}.L prev_done_{{ky}} ;;
    BEQ LR9 CR0 prev_zero_{{ky}} ;;
    SET LR12 LR10 ;;
    DEC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; B prev_done_{{ky}} ;;
prev_zero_{{ky}}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
prev_done_{{ky}}:
{% endif %}
{% if padding %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR13 ; SET LR12 LR13 ;;
    INC LR12 128 ;;
{% set next_slot = 'LR12' %}
{% else %}
{% set next_slot = 'LR3' %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR13 ; ADD LR12 LR10 CR1 {% if pitch > 1 %}; BGE.S LR9 {{ cr.ends }}.L next_zero_{{ky}}{% endif %} ;;
{% endif %}
{% if pitch > 1 %}
{% if padding %}
    BGE.S LR9 {{ cr.ends }}.L next_zero_{{ky}} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR12 ; INC LR10 1 ;;
    DEC LR10 1 ; B next_done_{{ky}} ;;
{% else %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} {{ next_slot }} ; B next_done_{{ky}} ;;
{% endif %}
next_zero_{{ky}}:
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ next_slot }} ;;
next_done_{{ky}}:
    LD.MULT R0 LR11 {{ cr.weights }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR7 {{ full }} ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV LR8 R1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR7 {{ full }} ; ADD LR11 LR11 {{ cr.steps }}.L ; INC LR10 {{ pitch }} {% if padding %}; INC LR3 1 ; B tap_done_{{ky}}{% endif %} ;;
{% if padding %}
skip_{{ky}}:
    ADD LR11 LR11 {{ cr.steps }}.H ; INC LR10 {{ pitch }} ; INC LR3 1 ;;
tap_done_{{ky}}:
{% endif %}
{% endmacro %}

{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    DEC LR1 1 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
{% if not padding %}
    ADD LR3 LR13 LR13 ;;
{% endif %}
channel:
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ; DEC LR5 {{ padding * pitch }} ;;
{% endif %}
pack_start:
    SET LR15 CR0 ;;
line_start:
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    SET LR8 {{ cr.widths }}.L ; BEQ LR15 CR0 row_start ;;
    B pixel ;;
row_start:
    LD.MULT R0 LR2 {{ cr.weights }} ; SET LR7 CR0 ; SET LR12 LR2 ;;
    INC LR12 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.weights }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
pixel:
    ADD LR10 LR5 LR9 ; ADD LR11 LR2 LR6 ;;
    INC LR11 2 ;;
channel_tap:
{% if padding %}
    SET LR3 LR4 ;;
{% endif %}
{% for ky in range(kh) %}
    {{ tap(ky) }}
{% endfor %}
{% if cin > 1 %}
    SUB LR12 LR11 LR2 ;;
    SUB LR12 LR12 LR6 ;;
    ADD LR10 LR10 {{ cr.plane_step }} ; BLT.S LR12 {{ cr.weight_step }} channel_tap ;;
{% endif %}
    INC LR7 1 ; INC LR14 1 ; INC LR6 2 ;;
    BGE.S LR14 {{ cr.bounds }}.L line_end ;;
    BLT.S LR6 {{ cr.steps }}.H pixel_advanced ;;
    SET LR6 CR0 ; INC LR8 16 ;;
    BLT.S LR8 {{ cr.widths }}.H pixel_advanced ;;
    SET LR8 {{ cr.widths }}.L ; INC LR9 1 ;;
pixel_advanced:
    BLT.S LR7 LR13 pixel ;;
    {{ store(full) }}
    B row_start ;;
line_end:
    INC LR4 {{ stride }} ; INC LR5 {{ stride * pitch }} ; INC LR15 1 ;;
    BGE.S LR4 {{ cr.ends }}.H channel_end ;;
    SET LR12 CR0 ;;
    INC LR12 9 ;;
    BGE.S LR15 LR12 pack_end ;;
    BLT.S LR7 LR13 line_start ;;
    {{ store(full) }}
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    SET LR8 {{ cr.widths }}.L ; B row_start ;;
pack_end:
    {{ store(cr.tails ~ '.H') }}
    B pack_start ;;
channel_end:
    {{ store(cr.tails ~ '.L') }}
{% if extra %}
{% for row in range(extra) %}
    {{ store(cr.full ~ '.H') }}
{% endfor %}
{% endif %}
    ADD LR2 LR2 {{ cr.weight_step }} ;;
    BLT.S LR2 {{ cr.weight_end }} channel ;;
    HALT ;;
