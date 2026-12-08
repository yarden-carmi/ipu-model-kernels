{% set tiles = (in0_d3 + 127) // 128 %}
{% macro vector_max(bottom, step, prev=false, slot='LR0') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC {{ bottom }} {{ cr.in0 }} LR5 ; INC {{ bottom }} {{ step }} ;;
    MULT.RC.VE LR4 CR1 0 LR8 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.MAX {% if prev %}; LD.MULT R0 LR0 {{ cr.window }}{% endif %} ;;
    MULT.RC.VE LR6 CR1 0 LR8 {{ cr.one }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ cr.qf_in0 }}.L {{ cr.window }} {{ slot }} ;;
{% endmacro %}
{% macro compact(offset) -%}
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.H {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off {{ offset }}
{%- endmacro %}
{% macro store() -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
{% if in0_d3 > 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR1 ; SET LR5 CR0 ; SET LR6 CR1 ;;
    INC LR5 128 ; INC LR6 128 ; SET LR8 CR0 ;;
    DEC LR8 1 ; SET LR3 CR0 ; DEC LR1 {{ 2 if tiles == 1 else 3 }} ;;
    DEC LR3 1 ;;
vector_channel:
    SET LR2 LR15 ; SET LR13 CR0 ;;
    SUB LR2 LR2 {{ cr.rows }} ;;
{% if tiles == 1 %}
    {# Reduce the next window while loading the previous window's maxima.
       Emit and prefetch the next top row in the same word. #}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 2 ;;
    {{ vector_max('LR3', 2) }}
    {% if out0_d2 > 1 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 2 ;;
    {% if out0_d2 > 2 %}
vector_row:
    {{ vector_max('LR3', 2, true) }}
    {{ compact('LR0') }} ; {{ store() }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 2 ; ADD LR2 LR2 {{ cr.rows }} ; INC LR13 1 ; BLT.S LR13 {{ cr.outbeforetail }} vector_row ;;
    {% endif %}
    {{ vector_max('LR3', 2, true) }}
    {{ compact('LR0') }} ; {{ store() }} ; ADD LR2 LR2 {{ cr.rows }} ;;
    {% endif %}
    LD.MULT R0 LR0 {{ cr.window }} ;;
    {{ compact('LR0') }} ; {{ store() }} ; ADD LR2 LR2 {{ cr.rows }} ; INC LR15 1 ; BLT.S LR15 {{ cr.lastchannel }} vector_channel ;;
{% else %}
    SET LR10 CR1 ;;
    INC LR10 1 ;;
vector_wide_row:
    {% for tile in range(2) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 {{ 3 if tile == 0 else 1 }} ;;
    {{ vector_max('LR3', 3 if tile == 0 else 1, false, 'LR0' if tile == 0 else 'LR4') }}
    {% endfor %}
    LD.MULT R0 LR0 {{ cr.window }} ;;
    {{ compact('LR0') }} ; LD.MULT R0 LR4 {{ cr.window }} ;;
    {{ compact('LR10') }} ; {{ store() }} ; ADD LR2 LR2 {{ cr.rows }} ; INC LR13 1 ; BLT.S LR13 {{ cr.outlastrow }} vector_wide_row ;;
    INC LR15 1 ; BLT.S LR15 {{ cr.lastchannel }} vector_channel ;;
{% endif %}
    HALT ;;
{% elif k == 2 and padding == 0 and stride == 2 and in0_d3 <= 64 and in0_d2 % (128 // in0_d3) == 0 and 128 // in0_d3 == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ;;
packed_channel:
    SET LR3 LR15 ; SET LR13 CR0 ;;
packed_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR6 1 ; INC LR9 {{ in0_d3 - 1 }} ;;
packed_col:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; DEC LR9 {{ in0_d3 - 1 }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 {{ in0_d3 - 1 }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; BLT.S LR6 {{ cr.outlast }} packed_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.rows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} packed_row ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} packed_channel ;;
    HALT ;;
{% elif k == 2 and padding == 0 and stride == 2 and tiles == 2 and out0_d3 % 8 == 0 %}
{% macro block(label, limit) %}
{{ label }}:
    {% for p in range(2) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.halflast }}.H ; INC LR6 1 ; INC LR11 2 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.halflast }}.H ; INC LR10 2 ; INC LR9 2 ;;
    {% endfor %}
    {% for p in range(6) %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 {% if loop.last %}; INC LR10 12 ; INC LR11 12 ; BLT.S LR6 {{ limit }} {{ label }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
wide_fast_channel:
    SET LR3 LR15 ; SET LR13 CR0 ;;
wide_fast_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR10 ; DEC LR6 1 ; INC LR9 127 ;;
    SET LR11 CR0 ; INC LR1 2 ;;
    INC LR11 128 ; LD.MULT R1 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR11 ;;
    DEC LR1 1 ; DEC LR11 2 ;;
    {{ block('wide_fast_a', cr.halflast ~ '.L') }}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR10 ; INC LR9 127 ;;
    SET LR11 CR0 ; INC LR1 2 ;;
    INC LR11 128 ; LD.MULT R1 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR11 ;;
    INC LR1 1 ; DEC LR11 2 ;;
    {{ block('wide_fast_b', cr.outlast) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.rows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} wide_fast_row ;;
    {% if in0_d2 % 2 %}INC LR1 2 ;;{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} wide_fast_channel ;;
    HALT ;;
{% elif k == 2 and padding == 0 and stride == 2 and tiles == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ;;
wide_channel:
    SET LR3 LR15 ; SET LR13 CR0 ;;
wide_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 2 ; DEC LR6 1 ; INC LR9 127 ;;
wide_column:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; BLT.S LR6 {{ cr.halflast }}.L wide_column ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR1 1 ; SET LR9 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 2 ; INC LR9 127 ;;
wide_column2:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; BLT.S LR6 {{ cr.outlast }} wide_column2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.rows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} wide_row ;;
    {% if in0_d2 % 2 %}INC LR1 2 ;;{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} wide_channel ;;
    HALT ;;
{% elif k == 2 and padding == 0 and stride == 2 and tiles == 1 %}
{% macro fast_pixel(branch=false) %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; DEC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 {% if branch %}; BLT.S LR6 {{ cr.outlast }} fast_column{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ;;
fast_channel:
    SET LR3 LR15 ; SET LR13 CR0 ;;
fast_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 1 ; DEC LR6 1 ; INC LR9 127 ;;
    {% if out0_d3 <= 32 %}
    {% for x in range(out0_d3) %}{{ fast_pixel() }}{% endfor %}
    {% else %}
fast_column:
    {{ fast_pixel(true) }}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.rows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} fast_row ;;
    {% if in0_d2 % 2 %}INC LR1 1 ;;{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} fast_channel ;;
    HALT ;;
{% else %}
{% macro tap(first=false) -%}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L
{%- endmacro %}
{% macro gather(first) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR11 1 ;;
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
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
channel:
    SET LR3 LR15 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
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
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.rows }} ; INC LR2 {{ stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} row ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} channel ;;
    HALT ;;
{% endif %}
