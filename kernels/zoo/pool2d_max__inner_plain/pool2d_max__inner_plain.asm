{% set tiles = (in0_d3 + 127) // 128 %}
{% if k == 2 and padding == 0 and stride == 2 and tiles == 1 and out0_d2 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR3 1 ; SET LR15 CR0 ;;
fast_channel:
    SET LR13 CR0 ; SET LR5 CR0 ;;
fast_column:
    SET LR11 LR1 ; SET LR6 CR0 ;;
fast_row:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ; SET LR9 LR5 ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ;;
    INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.outheight }} fast_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR13 1 ; INC LR5 2 ;;
    BLT.S LR13 {{ cr.outwidth }} fast_column ;;
    ADD LR1 LR1 {{ cr.plane }} ;;
    INC LR15 1 ;; BLT.S LR15 {{ cr.channel_count }} fast_channel ;;
    HALT ;;
{% else %}
{% macro tap(first=false, tag='') %}
    SET LR11 LR1 ; SET LR12 LR10 ; SET LR9 LR7 ;;
    {% for bit in range(tiles.bit_length()) %}
    {% if (tiles // (2 ** bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if not loop.last %}ADD LR12 LR12 LR12 ;;{% endif %}
    {% endfor %}
    {% if tiles > 1 %}
tap_chunk_{{ 'first' if first else 'next' }}{{ tag }}:
    BLT.S LR9 {{ cr.fullcount }} tap_ready_{{ 'first' if first else 'next' }}{{ tag }} ;;
    DEC LR9 128 ; INC LR11 1 ; B tap_chunk_{{ 'first' if first else 'next' }}{{ tag }} ;;
tap_ready_{{ 'first' if first else 'next' }}{{ tag }}:
    {% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR14 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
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
    {% if k == 2 and padding == 0 %}
    {{ tap(true, 'a') }}
    INC LR10 1 ;;
    {{ tap(false, 'b') }}
    INC LR7 1 ; DEC LR10 1 ;;
    {{ tap(false, 'c') }}
    INC LR10 1 ;;
    {{ tap(false, 'd') }}
    {% else %}
    {{ tap(true) }}
    INC LR10 1 ;;
tap_y_check:
    BLT.S LR10 LR13 tap_next ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 tap_next ;;
    SET LR10 CR0 ;;
tap_next:
    {{ tap(false) }}
    INC LR10 1 ; B tap_y_check ;;
pixel_done:
    {% endif %}
    INC LR4 1 ; INC LR6 1 ; INC LR2 {{ stride }} ;;
    BGE.S LR4 {{ cr.outheight }} row_end ;;
    BLT.S LR6 {{ cr.fullcount }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ; B row ;;
row_end:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR15 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR15 {{ cr.outwidth }} column ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.channel_count }} channel ;;
    HALT ;;
{% endif %}
