{% set tiles = (in0_d3 + 127) // 128 %}
{% set p0 = [1, 128 // out0_d2] | max %}
{% set pack = p0 if out0_d3 % p0 == 0 else 1 %}
{% macro tap(first, label) %}
    {% if tiles == 1 %}
    ADD LR11 LR1 LR7 ; SET LR9 LR10 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L ;;
    {% else %}
    SET LR11 LR1 ; SET LR12 LR7 ;;
    {% for bit in range(tiles.bit_length()) %}
    {% if (tiles // (2 ** bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if not loop.last %}ADD LR12 LR12 LR12 ;;{% endif %}
    {% endfor %}
    SET LR9 LR10 ;;
    {% if tiles > 1 %}
chunk_{{ label }}:
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR9 LR12 chunk_done_{{ label }} ;;
    DEC LR9 128 ; INC LR11 1 ; BEQ LR0 LR0 chunk_{{ label }} ;;
chunk_done_{{ label }}:
    {% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR14 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    {% if k == 2 and padding == 0 and stride == 2 and tiles == 1 %}
    SET LR7 LR5 ; SET LR10 LR2 ;;
    {{ tap(true, 'fast_first') }}
    INC LR10 1 ;;
    {{ tap(false, 'fast_second') }}
    INC LR7 1 ; DEC LR10 1 ;;
    {{ tap(false, 'fast_third') }}
    INC LR10 1 ;;
    {{ tap(false, 'fast_fourth') }}
    {% else %}
    SET LR7 LR5 ; SET LR8 LR5 ; SET LR10 LR2 ;;
    SET LR13 LR2 ; INC LR8 {{ k }} ;;
    INC LR13 {{ k }} ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR8 y_end_ok ;;
    SET LR8 {{ cr.height }} ;;
y_end_ok:
    BGE.S LR10 LR0 x_start_ok ;;
    SET LR10 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR13 x_end_ok ;;
    SET LR13 {{ cr.width }} ;;
x_end_ok:
    {{ tap(true, 'first') }}
    INC LR10 1 ;;
    {% if k <= 3 %}
    {% for yy in range(k) %}
    {% for xx in range(k) %}
    {% if yy * k + xx < k * k - 1 %}
    BLT.S LR10 LR13 tap_valid_{{ yy }}_{{ xx }} ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 tap_valid_{{ yy }}_{{ xx }} ;;
    SET LR10 CR0 ;;
tap_valid_{{ yy }}_{{ xx }}:
    {{ tap(false, 'next_' ~ yy ~ '_' ~ xx) }}
    INC LR10 1 ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% else %}
tap_loop:
    BLT.S LR10 LR13 tap_valid_loop ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 tap_valid_loop ;;
    SET LR10 CR0 ;;
tap_valid_loop:
    {{ tap(false, 'loop') }}
    INC LR10 1 ; BEQ LR0 LR0 tap_loop ;;
    {% endif %}
pixel_done:
    {% endif %}
    INC LR6 1 ; INC LR15 1 ; INC LR5 {{ stride }} ;;
    {% if out0_d2 > 128 %}
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR6 LR12 no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
no_full_store:
    {% endif %}
    BLT.S LR15 {{ cr.outheight }} column ;;
    INC LR4 1 ; INC LR2 {{ stride }} ;;
    {% if pack > 1 %}
    SET LR12 CR0 ;;
    INC LR12 {{ out0_d2 * pack }} ;;
    BLT.S LR6 LR12 row_continue ;;
    {% endif %}
    {% if out0_d2 % 128 != 0 or pack > 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
    {% endif %}
row_continue:
    BLT.S LR4 {{ cr.outwidth }} row ;;
    ADD LR1 LR1 {{ cr.plane }} ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.channel_count }} channel ;;
    HALT ;;
