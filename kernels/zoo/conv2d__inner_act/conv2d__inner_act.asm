{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set nx = (in0_d3 + 127) // 128 %}
{% set n = 32 if cin % 32 == 0 else 1 %}

{# Each coefficient row carries all three horizontal taps for a block
   of input channels. R0/R1 carry the leading digit and residual. #}
{% macro bias_start(first) %}
    SET LR4 LR3 ; SET LR7 CR0 ;;
    LD.MULT R0 LR4 {{ cr.weights }} ;;
    LD.MULT R1 LR4 {{ cr.weights }} ; INC LR4 1 ; INC LR7 {{ 3*n }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{{ '.FIRST' if first else '' }} ; DEC LR4 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR7 128 ;;
{% endmacro %}
{% macro channel_products(tile, lo, hi, next) %}
{% set gap = 3-hi+lo %}
{% for k in range(lo, hi) %}
{% set base = ['LR8', 'LR0', 'LR9'][k] if tile == 0 else ['LR11', 'LR10', 'LR13'][k] %}
{% set mask = 'LR14' if tile == 0 and k == 0 else ('LR8' if in0_d3 == 128 and k == 2 else 'LR0') %}
    MULT.RC.VE {{ base }} LR7 0 {{mask}} {{ ds }} {{ q }} ; ACC.ADD ; DEC LR7 {{ 127-gap if loop.first else 127 }} ;;
    MULT.RC.VE {{ base }} LR7 0 {{mask}} {{ ds }} {{ q }} ; ACC.ADD ; INC LR7 128 {% if loop.last %}; ADD LR5 LR5 {{ cr.channel_step }} {% if next == 'ahead' %}; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; BLT.S LR7 LR15 channel_ahead_{{ caller() }} {% elif next == 'loop' %}; BLT.S LR7 {{ cr.coeff_end }}.{{'H' if hi == 2 else 'L'}} channel_{{ caller() }} {% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro taps(tile, phase, lo, hi) %}
{% for ky in range(3) %}
{% set tag = tile ~ '_' ~ phase ~ '_' ~ ky %}
{% if ky == 0 %}    BEQ LR2 CR0 skip_{{tag}} ;;
{% elif ky == 2 %}    BEQ LR2 {{ cr.last_y }} skip_{{tag}} ;;
{% endif %}
    SET LR5 LR12 ; ADD LR6 LR4 {{ cr.bank_rows }} ;;
{% if ky == 0 %}    DEC LR5 {{ nx }} ;;
{% elif ky == 2 %}    INC LR5 {{ nx }} ;;
{% endif %}
bank_{{tag}}:
    LD.MULT R0 LR4 {{ cr.weights }} ; SET LR7 CR0 ;;
    LD.MULT R1 LR4 {{ cr.weights }} ; INC LR4 1 ; INC LR7 {{124+hi}} ;;
    INC LR4 1 ;;
{% if nx == 1 %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% if n > 1 %}
    SET LR15 {{ cr.coeff_end }}.{{'H' if hi == 2 else 'L'}} ;;
    DEC LR15 3 ;;
channel_ahead_{{tag}}:
    {% call channel_products(tile, lo, hi, 'ahead') %}{{tag}}{% endcall %}
{% endif %}
    {% call channel_products(tile, lo, hi, 'end') %}{{tag}}{% endcall %}
{% else %}
channel_{{tag}}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR10 ;;
    {% call channel_products(tile, lo, hi, 'loop') %}{{tag}}{% endcall %}
{% endif %}
    BLT.S LR4 LR6 bank_{{tag}} ;;
{% if ky != 1 %}
    B end_{{tag}} ;;
skip_{{tag}}:
    ADD LR4 LR4 {{ cr.bank_rows }} ;;
end_{{tag}}:
{% endif %}
{% endfor %}
{% endmacro %}
{% macro scan(tile) %}
{% if tile == nx - 1 and in0_d3 % 128 != 0 %}
    {# Accumulate the positive horizontal tap in isolation, then zero the
       one destination lane whose source is outside the stored scanline. #}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; SET LR4 LR3 ;;
    {{ taps(tile, 'right', 2, 3) }}
    SET LR7 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.RESHAPE LRD8 LRD6 7 {% if in0_d3 % 128 != 1 %}; ADDBI LRD6 {{in0_d3 % 128 - 1}}{% endif %} ;;
    {{ bias_start(false) }}
    {{ taps(tile, 'rest', 0, 2) }}
{% else %}
    {{ bias_start(true) }}
    {{ taps(tile, 'all', 0, 3) }}
{% endif %}
    INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.{{ 'H' if tile else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    DEC LR8 1 ; INC LR9 1 ; INC LR14 1 ;;
{% if nx == 2 %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR10 128 ; INC LR11 127 ; INC LR13 129 ;;
{% endif %}
output_channel:
    SET LR2 CR0 ; SET LR12 CR0 ;;
output_y:
{% for t in range(nx) %}
    {{ scan(t) }}
{% endfor %}
    INC LR2 1 ; INC LR12 {{ nx }} ; BLT.S LR2 {{ cr.last_y }} output_y ;;
    ADD LR3 LR3 {{ cr.oc_rows }} ; BLT.S LR3 {{ cr.last_oc }} output_channel ;;
    HALT ;;
