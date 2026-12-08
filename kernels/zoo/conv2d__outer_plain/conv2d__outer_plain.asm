{% set ib = (in0_d1 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR4', -padding * (in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ; SET LR11 CR0 ;;
out_x:
    SET LR6 LR5 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ;;
    SET LR7 LR2 ; SET LR12 LR4 ;;
{% for y in range(kh) %}
    SET LR8 LR3 ; SET LR9 LR12 ; SET LR10 CR0 ;;
{% for s in range(stride - 1) %}    ADD LR8 LR8 LR3 ;;{% endfor %}
    {{ offset('LR8', -padding) }}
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
{% endfor %}
    INC LR11 1 ; INC LR3 1 ; {{ offset('LR4', stride * ib) }}
    SET LR15 CR0 ;; {{ offset('LR15', 128) }}
    BLT.S LR11 LR15 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
not_full:
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR3 LR15 out_x ;;
    {% if out0_d3 % 128 != 0 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;; INC LR1 1 ;;{% endif %}
    {{ offset('LR4', stride * ib * (in0_d3 - out0_d3)) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    {{ offset('LR5', 2 + 2 * kh * kw * ib) }}
    INC LR0 1 ; SET LR15 CR0 ;; {{ offset('LR15', out0_d1) }}
    BLT.S LR0 LR15 channel ;;
    HALT ;;
