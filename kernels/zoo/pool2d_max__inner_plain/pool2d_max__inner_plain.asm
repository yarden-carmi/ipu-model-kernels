{% set tiles = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // out0_d3]|max %}
{% set pack = candidate if out0_d2 % candidate == 0 else 1 %}
{% if k == 2 and stride == 2 and padding == 0 and tiles == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR3 1 ; SET LR15 CR0 ;;
fast_channel:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
fast_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR9 CR0 ; SET LR4 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR9 127 ;;
fast_column:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR4 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    INC LR6 1 ; BLT.S LR4 {{ cr.outwidth }} fast_column ;;
    INC LR13 1 ; INC LR14 1 ; SET LR8 CR0 ;;
    INC LR8 {{ pack }} ;;
    BLT.S LR14 LR8 fast_next_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ; SET LR14 CR0 ;;
fast_next_row:
    BLT.S LR13 {{ cr.outheight }} fast_row ;;
    {% if in0_d2 % 2 %}INC LR1 1 ;;{% endif %}
    INC LR15 1 ;; BLT.S LR15 {{ cr.channel_count }} fast_channel ;;
    HALT ;;
{% else %}
{% macro tap(first=false) -%}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L
{%- endmacro %}
{% macro gather(first) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ; SET LR9 LR12 ;;
    {% if tiles == 2 %}LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ;;{% endif %}
    {{ tap(first) }} ;;
    {% for j in range(k - 1) %}
    INC LR9 1 ;;
    BGE.S LR9 LR10 gather_end_{{ first }} ;;
    {{ tap() }} ;;
    {% endfor %}
gather_end_{{ first }}:
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR15 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;; SET LR14 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    SET LR12 LR5 ; SET LR10 LR5 ;;
    INC LR10 {{ k }} ;;
    BGE.S LR12 LR0 x_start_ok ;;
    SET LR12 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR10 x_end_ok ;;
    SET LR10 {{ cr.width }} ;;
x_end_ok:
    SET LR7 LR2 ; SET LR8 LR2 ;;
    INC LR8 {{ k }} ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR8 y_end_ok ;;
    SET LR8 {{ cr.height }} ;;
y_end_ok:
    ADD LR11 LR1 LR7 ;;
    {% if tiles == 2 %}ADD LR11 LR11 LR7 ;;{% endif %}
    DEC LR11 1 ;;
    {{ gather(true) }}
    BGE.S LR7 LR8 pixel_done ;;
tap_row:
    {{ gather(false) }}
    BLT.S LR7 LR8 tap_row ;;
pixel_done:
    INC LR4 1 ; INC LR5 {{ stride }} ; INC LR6 1 ;;
    {% if out0_d3 > 128 %}
    BGE.S LR4 {{ cr.outwidth }} no_full_store ;;
    SET LR8 CR0 ;; INC LR8 128 ;;
    BLT.S LR6 LR8 no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
no_full_store:
    {% endif %}
    BLT.S LR4 {{ cr.outwidth }} column ;;
    INC LR2 {{ stride }} ; INC LR13 1 ;;
    {% if pack > 1 %}
    INC LR14 1 ; SET LR8 CR0 ;; INC LR8 {{ pack }} ;;
    BLT.S LR14 LR8 next_row ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
    {% if pack > 1 %}SET LR14 CR0 ; BLT.S LR13 {{ cr.outheight }} next_row ;; B channel_done ;;
next_row:
    {% endif %}
    {% if pack == 1 %}BLT.S LR13 {{ cr.outheight }} row ;{% else %}B row ;{% endif %} ;;
channel_done:
    ADD LR1 LR1 {{ cr.plane }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channel_count }} channel ;;
    HALT ;;
{% endif %}
