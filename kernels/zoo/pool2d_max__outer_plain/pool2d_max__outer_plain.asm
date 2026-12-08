{% set blocks = (in0_d1 + 127) // 128 %}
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
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR1 CR0 ; SET LR14 CR0 ;;
channel:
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
    {{ tap(true) }}
    INC LR10 1 ; ADD LR11 LR11 {{ cr.pitch }} ;;
tap_y_check:
    BLT.S LR10 LR13 tap_next ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 reset_address ;;
    SET LR10 CR0 ;;
reset_address:
    {{ address() }}
tap_next:
    {{ tap(false) }}
    INC LR10 1 ; ADD LR11 LR11 {{ cr.pitch }} ; B tap_y_check ;;
pixel_done:
    INC LR14 1 ;;
    {% if blocks > 1 %}BLT.S LR14 {{ cr.channel_count }} full_store ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B stored ;;
    {% if blocks > 1 %}
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
stored:
    INC LR1 1 ; BLT.S LR14 {{ cr.channel_count }} channel ;;
    {% else %}
stored:
    {% endif %}
    INC LR4 1 ; INC LR2 {{ stride }} ;;
    BLT.S LR4 {{ cr.outheight }} row ;;
    INC LR15 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR15 {{ cr.outwidth }} column ;;
    HALT ;;
