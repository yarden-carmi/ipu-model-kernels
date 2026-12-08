{% set ib = (in0_d1 + 127) // 128 %}
{% set unroll_taps = kh == 3 and kw == 3 and stride == 1 and padding == 1 and in0_d2 == out0_d2 and in0_d3 == out0_d3 and ib <= 3 %}
{% set pipeline = unroll_taps and in0_d2 > 2 and in0_d3 > 2 and (in0_d3 - 3) * ib + 1 <= 255 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro interior() %}
    {# A fully in-bounds window needs no tap guards. Load the next input
       chunk during the residual multiply, including across tap rows. #}
    BLT.S LR7 CR0 border ; SET LR9 LR12 ;;
    BGE.S LR7 {{ cr.interior_yend }} border ;;
    BLT.S LR2 CR0 border ;;
    BGE.S LR2 {{ cr.interior_yend }} border ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
{% for i in range(9 * ib) %}
    {% set last = loop.last %}
    {% set next_step = (in0_d3 - 3) * ib + 1 if (i + 1) % (3 * ib) == 0 else 1 %}
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    {% if i == 4 and ib == 1 %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 2 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 {{ next_step }} ;;
    {% else %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT R1 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    MULT.RC.VV LR14 R1 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 {% if not last %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 {{ next_step }} {% else %}; B pixel_done {% endif %} ;;
    {% endif %}
{% endfor %}
border:
{% endmacro %}
{% macro dot_rows() %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for c in range(ib) %}
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR14 ; INC LR9 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR9 {{ cr.in0 }} {% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR4', -padding * (in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ;;
out_x:
    SET LR6 LR5 ; SET LR7 LR3 ; SET LR12 LR4 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
{% for s in range(stride - 1) %}    ADD LR7 LR7 LR3 ;;{% endfor %}
    {{ offset('LR7', -padding) }}
    MULT.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; INC LR6 {{ 1 if bias else 2 }} {% if bias %}; LD.MULT R0 LR6 {{ cr.weights }} {% endif %} ;;
{% if bias %}
    MULT.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ;;
{% endif %}
{% if pipeline %}{{ interior() }}{% endif %}
{% for y in range(kh) %}
{% if unroll_taps %}
    {# For same-size 3x3 convolution, only the outer taps can hit padding. #}
    {% if y == 0 %}BLT.S LR7 CR0 row_skip_{{y}} ;;{% endif %}
    {% if y == 2 %}BGE.S LR7 {{ cr.input_hw }}.H row_skip_{{y}} ;;{% endif %}
    {% for x in range(3) %}
    {% if x == 0 %}SET LR9 LR12 ; BLT.S LR2 CR0 tap_skip_{{y}}_{{x}} ;;{% endif %}
    {% if x == 2 %}BGE.S LR2 {{ cr.interior_yend }} tap_skip_{{y}}_{{x}} ;;{% endif %}
    {{ dot_rows() }}
    {% if x != 1 %}
    B tap_done_{{y}}_{{x}} ;;
tap_skip_{{y}}_{{x}}:
    INC LR6 {{ 2 * ib }} ; INC LR9 {{ ib }} ;;
tap_done_{{y}}_{{x}}:
    {% endif %}
    {% endfor %}
    {% if y != 1 %}
    B row_done_{{y}} ;;
row_skip_{{y}}:
    INC LR6 {{ 6 * ib }} ;;
row_done_{{y}}:
    {% endif %}
    INC LR7 1 ; {{ offset('LR12', in0_d3 * ib) }}
{% else %}
    SET LR8 LR2 ; SET LR9 LR12 ; SET LR10 CR0 ;;
kx_{{y}}:
    BLT.S LR7 CR0 skip_{{y}} ;;
    BGE.S LR7 {{ cr.input_hw }}.H skip_{{y}} ;;
    BLT.S LR8 CR0 skip_{{y}} ;;
    BGE.S LR8 {{ cr.input_hw }}.L skip_{{y}} ;;
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ;;
    {% if not loop.last %}INC LR9 1 ;;{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
    B tap_end_{{y}} ;;
skip_{{y}}:
    {{ offset('LR6', 2 * ib) }}
tap_end_{{y}}:
    INC LR8 1 ; INC LR10 1 ; {{ 'INC LR9 ' ~ ib }} ;;
    BLT.S LR10 {{ cr.kernel_hw }}.L kx_{{y}} ;;
    INC LR7 1 ; {{ offset('LR12', in0_d3 * ib) }}
{% endif %}
{% endfor %}
{% if pipeline %}pixel_done:{% endif %}
    INC LR11 1 ; INC LR3 1 ; {{ offset('LR4', stride * in0_d3 * ib) }}
    {% if unroll_taps %}BLT.S LR11 {{ cr.special_limit }}.H not_full ;;
    {% else %}SET LR15 CR0 ;; {{ offset('LR15', 128) }}
    BLT.S LR11 LR15 not_full ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
not_full:
    {% if unroll_taps %}BLT.S LR3 {{ cr.input_hw }}.H out_x ;;
    {% else %}SET LR15 CR0 ;; {{ offset('LR15', out0_d2) }}
    BLT.S LR3 LR15 out_x ;;{% endif %}
{% set pack = [1, 128 // out0_d2] | max %}
{% set rem = (pack * out0_d2) % 128 %}
{% if rem %}
    SET LR15 CR0 ;; {{ offset('LR15', rem) }}
    BNE LR11 LR15 row_not_packed ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
row_not_packed:
{% endif %}
    {{ offset('LR4', stride * ib * (1 - in0_d3 * out0_d2)) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    {% if (out0_d3 % pack) * out0_d2 % 128 != 0 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;; INC LR1 1 ;;{% endif %}
    {{ offset('LR5', 2 + 2 * kh * kw * ib) }}
    INC LR0 1 ; SET LR15 CR0 ;; {{ offset('LR15', out0_d1) }}
    BLT.S LR0 LR15 channel ;;
    HALT ;;
