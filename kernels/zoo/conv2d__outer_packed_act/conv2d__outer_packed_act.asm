{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set ipack = 32 if in0_d1 <= 4 else (8 if in0_d1 <= 16 else 1) %}
{% set phase_bits = 5 if ipack == 32 else 3 %}
{% set iwidth = ((in0_d3 + ipack - 1) // ipack) * ib %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 and ipack == 1 %}

{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{# Accumulate the same high/residual weight digits as the spatial panel
   kernel, but transpose the panels: one weight row spans output channels.
   The selected input channel is now the scalar, not the weight. #}
{% macro mac(src, loop_label='') %}
    MULT.RC.{{ 'VV' if depthwise else 'VE' }} LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 {% if not depthwise %}; INC LR11 1{% endif %} ;;
    MULT.RC.{{ 'VV' if depthwise else 'VE' }} LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 {% if loop_label %}; BLT.S LR11 LR15 {{ loop_label }}{% endif %} ;;
{% endmacro %}

{% macro pixel_block(b) %}
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ; SET LR6 LR2 ; SET LR8 LR4 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ; SET LR13 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ;;
ky_{{ b }}:
    SET LR7 LR3 ; SET LR9 LR8 ; SET LR14 CR0 ;;
{% if ipack > 1 %}    SET LR15 LR1 ;;
{% endif %}
    BLT.S LR6 CR0 skip_row_{{ b }} ;;
    BGE.S LR6 {{ cr.image }}.L skip_row_{{ b }} ;;
kx_{{ b }}:
    BLT.S LR7 CR0 skip_tap_{{ b }} ;;
    BGE.S LR7 {{ cr.image }}.H skip_tap_{{ b }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ; SET LR12 LR9 ; SET LR11 CR0 ;;
{% if depthwise %}
    {{ offset('LR12', b) }}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ mac('R0') }}
{% else %}
{% for i in range(ib) %}
{% set count = [128, in0_d1 - 128*i] | min %}
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR11 CR0 ;;
{% if ipack > 1 %}
{% set top_bit = 16 if count >= 16 else (8 if count >= 8 else (4 if count >= 4 else (2 if count >= 2 else 1))) %}
    SET LR11 LR15 ;;
{% for bit in [8, 4, 2, 1] %}
{% if bit < top_bit %}
    ADD LR11 LR11 LR11 ;;
{% if count // bit % 2 %}    ADD LR11 LR11 LR15 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endif %}
    DEC LR11 1 {% if not loop.last %}; INC LR12 1{% endif %} ;;
{% if count <= 16 %}
{% for c in range(count) %}
    {{ mac('LR11') }}
{% endfor %}
{% else %}
    SET LR15 CR0 ;;
    INC LR15 {{ count - 1 }} ;;
ic_{{ b }}_{{ i }}:
    {{ mac('LR11', 'ic_' ~ b ~ '_' ~ i) }}
{% endif %}
{% endfor %}
{% endif %}
    B next_tap_{{ b }} ;;
skip_tap_{{ b }}:
    ADD LR10 LR10 {{ cr.weight_steps }}.L ;;
next_tap_{{ b }}:
{% if ipack > 1 %}
    INC.MODP2 LR15 CR1 {{ phase_bits }} ;;
    BNE LR15 CR0 no_tap_carry_{{ b }} ;;
    INC LR9 1 ;;
no_tap_carry_{{ b }}:
    INC LR7 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.window }}.H kx_{{ b }} ;;
{% else %}
    INC LR7 1 ; INC LR9 {{ ib }} ; INC LR14 1 ; BLT.S LR14 {{ cr.window }}.H kx_{{ b }} ;;
{% endif %}
    B next_row_{{ b }} ;;
skip_row_{{ b }}:
    ADD LR10 LR10 {{ cr.weight_steps }}.H ;;
next_row_{{ b }}:
    INC LR6 1 ; ADD LR8 LR8 {{ cr.input_steps }}.L ; INC LR13 1 ; BLT.S LR13 {{ cr.window }}.L ky_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full ~ '.H' if b == ob - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR4', -padding * iwidth + ((-padding) // ipack) * ib) }}
scanline:
    SET LR3 CR0 ;;
    {{ offset('LR3', -padding) }}
{% if ipack > 1 %}
    SET LR1 CR0 ;;
    {{ offset('LR1', (-padding) % ipack) }}
{% endif %}
pixel:
    SET LR10 CR0 ;;
{% for b in range(ob) %}
    {{ pixel_block(b) }}
{% endfor %}
{% if ipack > 1 %}
    SET LR12 CR0 ;;
    INC LR12 {{ stride }} ;;
    INC.MODP2 LR1 LR12 {{ phase_bits }} ;;
    BGE.S LR1 LR12 no_pixel_carry ;;
    INC LR4 1 ;;
no_pixel_carry:
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.H pixel ;;
{% else %}
    INC LR3 {{ stride }} ; INC LR4 {{ stride * ib }} ; BLT.S LR3 {{ cr.output_ends }}.H pixel ;;
{% endif %}
    ADD LR4 LR4 {{ cr.input_steps }}.H ; INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.L scanline ;;
    HALT ;;
