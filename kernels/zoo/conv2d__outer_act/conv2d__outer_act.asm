{% set ib = (in0_d1 + 127) // 128 %}
{% set plane = out0_d2 * out0_d3 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro bias() %}
    SET LR8 LR2 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR13 CR0 ;;
    {{ offset('LR4', -padding) }}
    {{ offset('LR5', -padding) }}
    {{ offset('LR6', -padding * (in0_d3 + 1) * ib) }}
    {{ bias() }}
pixel:
{% for dy in range(kh) %}
{% for dx in range(kw) %}
    SET LR15 LR4 ;;
    {{ offset('LR15', dy) }}
    BLT.S LR15 CR0 skip_{{dy}}_{{dx}} ;;
    BGE.S LR15 {{ cr.v9 }} skip_{{dy}}_{{dx}} ;;
    SET LR15 LR5 ;;
    {{ offset('LR15', dx) }}
    BLT.S LR15 CR0 skip_{{dy}}_{{dx}} ;;
    BGE.S LR15 {{ cr.v10 }} skip_{{dy}}_{{dx}} ;;
    SET LR7 LR6 ; SET LR8 LR2 ;;
    {{ offset('LR7', (dy * in0_d3 + dx) * ib) }}
    {{ offset('LR8', 2 + 2 * (dy * kw + dx) * ib) }}
{% for b in range(ib) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.weights }} LR9 ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR9 ; INC LR8 1 ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ; INC LR8 1 ;;
    {% if not loop.last %}INC LR7 1 ;;{% endif %}
{% endfor %}
skip_{{dy}}_{{dx}}:
{% endfor %}
{% endfor %}
    INC LR3 1 ; INC LR13 1 ;;
    SET LR12 CR0 ;; {{ offset('LR12', plane) }}
    BGE.S LR3 LR12 finish_plane ;;
    SET LR12 CR0 ;; INC LR12 128 ;;
    BLT.S LR13 LR12 next_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR13 CR0 ;;
    {{ bias() }}
next_pixel:
    {{ offset('LR5', stride) }}
    {{ offset('LR6', stride * ib) }}
    SET LR12 CR0 ;; {{ offset('LR12', out0_d3 * stride - padding) }}
    BLT.S LR5 LR12 pixel ;;
    SET LR5 CR0 ;; {{ offset('LR5', -padding) }}
    {{ offset('LR4', stride) }}
    {{ offset('LR6', stride * ib * (in0_d3 - out0_d3)) }}
    B pixel ;;
finish_plane:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% if ((plane + 127) // 128) % 2 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
    {{ offset('LR2', 2 + 2 * kh * kw * ib) }}
    INC LR10 1 ; SET LR12 CR0 ;; {{ offset('LR12', out0_d1) }}
    BLT.S LR10 LR12 channel ;;
    HALT ;;
