{% set tiles = (in0_d3 + 127) // 128 %}
{% if k == 2 and padding == 0 and stride == 2 and tiles == 1 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; DEC LR3 1 ;;
fast_row:
    SET LR5 CR0 ; SET LR8 CR0 ;;
fast_column:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR14 LR2 ;;
    DEC LR6 1 ; DEC LR14 1 ;;
fast_channel:
    LD.MULT R0 LR14 {{ cr.in0 }} ; INC LR14 1 ; INC LR6 1 ; SET LR9 LR5 ;;
    LD.MULT R1 LR14 {{ cr.in0 }} ; INC LR14 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR14 2 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; ADD LR14 LR14 {{ cr.plane }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.channel_count }} fast_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR5 2 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.outwidth }} fast_column ;;
    INC LR2 2 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} fast_row ;;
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
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; DEC LR3 1 ;
    {% if padding %}DEC LR2 {{ padding }} ;{% endif %} ;;
row:
    SET LR5 CR0 ; SET LR8 CR0 ;;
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
    SET LR4 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
channel:
    INC LR6 1 ; SET LR7 LR2 ; SET LR15 LR2 ;;
    INC LR15 {{ k }} ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR15 y_end_ok ;;
    SET LR15 {{ cr.height }} ;;
y_end_ok:
    ADD LR11 LR14 LR7 ;;
    {% if tiles == 2 %}ADD LR11 LR11 LR7 ;;{% endif %}
    DEC LR11 1 ;;
    {{ gather(true) }}
    BGE.S LR7 LR15 pixel_done ;;
tap_row:
    {{ gather(false) }}
    BLT.S LR7 LR15 tap_row ;;
pixel_done:
    INC LR4 1 ; ADD LR14 LR14 {{ cr.plane }} ;;
    BGE.S LR4 {{ cr.channel_count }} last_block ;;
    BLT.S LR6 {{ cr.lastlane }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ; B channel ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR5 {{ stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.outwidth }} column ;;
    INC LR2 {{ stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} row ;;
    HALT ;;
{% endif %}
