{% set ib = (in0_d1 + 127) // 128 %}
{% set scalar = groups == in0_d1 and groups == out0_d1 and ib == 1 %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro product(first=false, bias=false) %}
{% if bias or scalar %}
    MULT.RC.VE LR0 {{ 'CR1' if bias else 'LR14' }} 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ ds }}
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR8 {{ ds }}
{% endif %}
{% endmacro %}
{% macro pair(bias=false) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ product(bias, bias) }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ product(false, bias) }} ; INC LR5 1 ;;
{% endmacro %}
{% macro store(tail=false) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.ds_pair }}.{{ 'H' if tail else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR8 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR10', -padding * (in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ; SET LR12 LR10 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 LR15 ;;
    {{ pair(true) }}
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky:
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx:
    BLT.S LR6 CR0 skip ;;
    BGE.S LR6 {{ cr.bounds }}.L skip ;;
    BLT.S LR7 CR0 skip ;;
    BGE.S LR7 {{ cr.bounds }}.H skip ;;
{% for b in range(1 if scalar else ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {{ pair() }}
    {% if not loop.last %}INC LR9 1 ;;{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
    B tap_end ;;
skip:
    INC LR5 {{ 2 * (1 if scalar else ib) }} ;;
tap_end:
    INC LR7 1 ; INC LR13 1 ; INC LR9 {{ ib }} ;;
    BLT.S LR13 {{ cr.window }}.L kx ;;
    INC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.row_step }} ;;
    BLT.S LR11 {{ cr.window }}.H ky ;;
    INC LR8 1 ; INC LR3 {{ stride }} ; INC LR12 {{ stride * ib }} ;;
    BLT.S LR8 {{ cr.row_lanes }} not_full ;;
    {{ store() }}
not_full:
    BLT.S LR3 {{ cr.ends }}.L out_x ;;
    INC LR2 {{ stride }} ; ADD LR10 LR10 {{ cr.y_step }} ;;
    BLT.S LR2 {{ cr.ends }}.H out_y ;;
{% if (out0_d2 * out0_d3) % 128 %}
    {{ store(true) }}
{% endif %}
    ADD LR15 LR15 {{ cr.channel_step }} ; INC LR14 1 ;;
    BLT.S LR15 {{ cr.wr }} channel ;;
    HALT ;;
