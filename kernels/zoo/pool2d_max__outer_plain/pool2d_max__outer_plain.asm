{% set blocks = (in0_d1 + 127) // 128 %}
{% set pack = 2 %}
{% macro fast_three() %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR11 {{ blocks }} ; INC LR6 1 ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR10 {{ blocks }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR11 {{ blocks }} ;;
{% endmacro %}
{% if k == 2 and padding == 0 and stride == 2 and blocks == 1 and out0_d3 <= 128 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 {{ cr.outwidth }} ;;
    DEC LR1 1 ; DEC LR2 1 ; DEC LR15 1 ;;
    SET LR12 {{ cr.outheight }} ; DEC LR3 1 ;;
    DEC LR12 1 ;;
pool_row:
    SET LR5 CR0 ; ADD LR6 LR1 {{ cr.pitch }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
pool_col:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.pooled }} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR15 pool_more ;;
    ADD LR1 LR1 {{ cr.pitch }} ; INC LR4 1 ; BLT.S LR4 LR12 pool_row ;;
    SET LR14 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
gather_channel:
    {% if out0_d3 > 64 %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ;;
gather_pair:
    {% for segment in range(2) %}
    {% set count = 128 if segment == 0 else out0_d3 * 2 - 128 %}
    {% set trips = (count - 1) // 8 %}
    SET LR6 CR0 ; SET LR5 CR0 ;;
    DEC LR6 1 ; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1 ;;
    {% if trips %}
    SET LR7 CR0 ;;
    INC LR7 {{ trips - 1 }} ;;
gather_segment_{{ segment }}:
    {% for i in range(8) %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1 ; INC LR6 1{% if loop.last %} ; INC LR5 1 ; BLT.S LR5 LR7 gather_segment_{{ segment }}{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% for i in range(count - trips * 8) %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1{% endif %} ; INC LR6 1 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if segment == 0 else cr.packcount }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    {% endfor %}
    INC LR4 2 ;;
    BLT.S LR4 {{ cr.outheight }} gather_pair ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.plane }} gather_channel ;;
    HALT ;;
    {% elif out0_d2 % 2 == 0 %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR1 1 ; DEC LR6 1 ;;
gather_pair_fast:
    LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1 ; SET LR5 CR0 ;;
    {% set n = out0_d3 * 2 %}
    {% set trips = (n - 1) // 8 %}
    {% if trips %}
gather_eight:
    {% for i in range(8) %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1 ; INC LR6 1{% if loop.last %} ; INC LR5 1 ; BLT.S LR5 {{ cr.packcount }} gather_eight{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% for i in range(n - trips * 8) %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1{% endif %} ; INC LR6 1 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 2 ; SET LR6 CR0 ;;
    DEC LR6 1 ; BLT.S LR4 {{ cr.outheight }} gather_pair_fast ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.plane }} gather_channel ;;
    HALT ;;
    {% else %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR6 CR0 ; DEC LR1 1 ;;
    DEC LR6 1 ;;
gather_row:
    SET LR5 CR0 ;;
gather_col:
    LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1 ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ; INC LR6 1 ; INC LR5 1 ; BLT.S LR5 LR15 gather_col ;;
    INC LR9 1 ; INC LR4 1 ;;
    {% if pack > 1 %}BLT.S LR9 {{ cr.packcount }} gather_row ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    BLT.S LR4 {{ cr.outheight }} gather_row ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.plane }} gather_channel ;;
    HALT ;;
    {% endif %}
pool_more:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    BEQ LR0 LR0 pool_col ;;
{% elif k == 2 and padding == 0 and stride == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; SET LR5 {{ cr.outwidth }} ;;
    DEC LR5 {{ 2 if out0_d3 > 1 else 1 }} ;;
fast_channel:
    SET LR11 LR1 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
fast_row:
    ADD LR10 LR11 {{ cr.pitch }} ; SET LR15 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
fast_column:
    {% if out0_d3 > 1 %}
    {{ fast_three() }}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR10 {{ blocks }} ; INC LR15 1 ; BLT.S LR15 LR5 fast_column ;;
    {% endif %}
    {{ fast_three() }}
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; ADD LR11 LR11 {{ cr.pitch }} ; INC LR9 1 ; INC LR4 1 ;;
    {% if pack > 1 %}BLT.S LR9 {{ cr.packcount }} fast_next_row ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ; INC LR3 1 ;;
fast_next_row:
    BLT.S LR4 {{ cr.outheight }} fast_row ;;
    INC LR14 1 ;;
    {% if blocks > 1 %}
    SET LR7 CR0 ; INC LR7 128 ;;
    BGE.S LR14 LR7 fast_next_block ;;
    SET LR7 CR0 ; INC LR7 {{ blocks - 1 }} ;;
    BLT.S LR1 LR7 fast_channel ;;
    {% endif %}
    BLT.S LR14 {{ cr.plane }} fast_channel ;;
    HALT ;;
    {% if blocks > 1 %}
fast_next_block:
    INC LR1 1 ; SET LR14 CR0 ;;
    SET LR7 CR0 ; INC LR7 {{ blocks }} ;;
    BLT.S LR1 LR7 fast_channel ;;
    HALT ;;
    {% endif %}
{% else %}
{% macro add_scaled(src, factor) %}
    SET LR12 {{ src }} ;;
    {% for bit in range(factor.bit_length()) %}
    {% if (factor // (2 ** bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if not loop.last %}ADD LR12 LR12 LR12 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro address() %}
    SET LR11 LR1 ;;
    {{ add_scaled('LR7', blocks) }}
    {{ add_scaled('LR10', in0_d3 * blocks) }}
{% endmacro %}
{% macro tap(first=false) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.full }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR14 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    {% if k == 2 and padding == 0 and stride == 2 %}
    SET LR7 LR5 ; SET LR10 LR2 ; INC LR6 1 ;;
    {{ address() }}
    {{ tap(true) }}
    ADD LR11 LR11 {{ cr.pitch }} ;;
    {{ tap() }}
    SUB LR11 LR11 {{ cr.pitch }} ;;
    {% for n in range(blocks // 255) %}INC LR11 255 ;;{% endfor %}
    {% if blocks % 255 %}INC LR11 {{ blocks % 255 }} ;;{% endif %}
    {{ tap() }}
    ADD LR11 LR11 {{ cr.pitch }} ;;
    {{ tap() }}
    {% else %}
    SET LR7 LR5 ; SET LR8 LR5 ; SET LR10 LR2 ;;
    INC LR8 {{ k }} ; SET LR13 LR2 ;;
    INC LR13 {{ k }} ;;
    BGE.S LR7 LR0 x_start_ok ;;
    SET LR7 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR8 x_end_ok ;;
    SET LR8 {{ cr.width }} ;;
x_end_ok:
    BGE.S LR10 LR0 y_start_ok ;;
    SET LR10 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR13 y_end_ok ;;
    SET LR13 {{ cr.height }} ;;
y_end_ok:
    {{ address() }}
    INC LR6 1 ;;
    {{ tap(true) }}
    INC LR10 1 ; ADD LR11 LR11 {{ cr.pitch }} ;;
    {% for n in range(k * k - 1) %}
    BLT.S LR10 LR13 tap_next_{{ n }} ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 reset_address_{{ n }} ;;
    SET LR10 CR0 ;;
reset_address_{{ n }}:
    {{ address() }}
tap_next_{{ n }}:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; INC LR10 1 ; ADD LR11 LR11 {{ cr.pitch }} ;;
    {% endfor %}
pixel_done:
    {% endif %}
    INC LR15 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR15 {{ cr.outwidth }} column ;;
    INC LR9 1 ; INC LR4 1 ; INC LR2 {{ stride }} ;;
    {% if pack > 1 %}BLT.S LR9 {{ cr.packcount }} next_row ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR9 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
next_row:
    BLT.S LR4 {{ cr.outheight }} row ;;
    INC LR14 1 ;;
    {% if blocks > 1 %}
    SET LR7 CR0 ; INC LR7 128 ;;
    BGE.S LR14 LR7 next_block ;;
    SET LR7 CR0 ; INC LR7 {{ blocks - 1 }} ;;
    {% endif %}
    {% if blocks > 1 %}BLT.S LR1 LR7 channel ;;{% endif %}
    BLT.S LR14 {{ cr.plane }} channel ;;
    HALT ;;
{% if blocks > 1 %}
next_block:
    INC LR1 1 ; SET LR14 CR0 ;;
    SET LR7 CR0 ; INC LR7 {{ blocks }} ;;
    BLT.S LR1 LR7 channel ;;
    HALT ;;
{% endif %}
{% endif %}
