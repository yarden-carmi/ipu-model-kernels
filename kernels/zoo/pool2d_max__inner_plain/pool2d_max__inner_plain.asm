{% set tiles = (in0_d3 + 127) // 128 %}
{% set pack0 = [1, 128 // out0_d3] | max %}
{% set pack = pack0 if out0_d2 % pack0 == 0 else 1 %}
{% if k == 2 and padding == 0 and stride == 2 and tiles == 1 %}
{% macro pixel(branch=false) %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; DEC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 {% if branch %}; INC LR4 1{% endif %} ;;
    {% if branch %}BLT.S LR4 {{ cr.outwidth }} fast_column ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
    DEC LR3 1 ;;
fast_channel:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
fast_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR9 CR0 ; SET LR4 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR9 127 ;;
    {% if out0_d3 <= 32 %}
    {% for x in range(out0_d3) %}{{ pixel() }}{% endfor %}
    {% else %}
fast_column:
    {{ pixel(true) }}
    {% endif %}
    INC LR14 1 ; INC LR13 1 ;;
    {% if pack > 1 %}BLT.S LR14 {{ cr.packcount }} fast_next_row ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
fast_next_row:
    BLT.S LR13 {{ cr.outheight }} fast_row ;;
    {% if in0_d2 % 2 %}INC LR1 1 ;;{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.channel_count }} fast_channel ;;
    HALT ;;
{% else %}
{% macro gather(first) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR11 1 ;;
    {% if tiles == 2 %}LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ;;{% endif %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L ;;
    {% for j in range(k - 1) %}
    INC LR9 1 ;;
    BGE.S LR9 LR10 gather_end_{{ first }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    {% endfor %}
gather_end_{{ first }}:
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
channel:
    SET LR2 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ;;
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
    BLT.S LR4 {{ cr.outwidth }} column ;;
    INC LR14 1 ; INC LR2 {{ stride }} ; INC LR13 1 ;;
    {% if pack > 1 %}BLT.S LR14 {{ cr.packcount }} next_row ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR14 CR0 ; SET LR6 CR0 ;;
next_row:
    BLT.S LR13 {{ cr.outheight }} row ;;
    {% for n in range(0, in0_d2 * tiles, 255) %}INC LR1 {{ [255, in0_d2 * tiles - n] | min }} ;;{% endfor %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.channel_count }} channel ;;
    HALT ;;
{% endif %}
