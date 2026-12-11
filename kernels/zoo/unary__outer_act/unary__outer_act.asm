{% set chunks = (out0_d1 + 127) // 128 %}
{% macro numerator() %}INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endmacro %}
{% macro reciprocal(first) %}
    # A separate scale per scalar preserves small reciprocals next to large ones.
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST {% if first %}; {{ numerator() }}{% endif %} ;;
    # Compensate for the reciprocal unit's extra epsilon on subnormal inputs.
    MULT.RC.VE LR7 {{ cr.negative_epsilon }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
{% endmacro %}
{% macro products(more, label='', limit='') %}
{% for c in range(chunks) %}
    {% set ds = cr.channels_tail if c == chunks - 1 else cr.full %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if c != chunks - 1 %}; {{ numerator() }}{% elif more %}; LD.MULT R0 LR0 {{ cr.recip }}{% endif %} ;;
    # Keep negative overflows at a finite saturation magnitude for row scaling.
    MULT.RC.VE LR7 {{ cr.negative_max }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if c == chunks - 1 and more %}; {{ numerator() }} ; INC LR4 1 ; BLT.S LR4 {{ limit }} {{ label }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro pixels(label, limit, count) %}
    INC LR2 1 ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR4 LR7 ;;
    {{ reciprocal(true) }}
    LD.MULT R0 LR0 {{ cr.recip }} ; INC LR4 1 ;;
{% if count > 1 %}
{{ label }}:
    {{ reciprocal(false) }}
    {{ products(true, label, limit) }}
{% endif %}
    {{ products(false) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
    SET LR6 LR1 ;;
{% for i in range(5) %}
    INC LR3 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR3 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR7 ;;
{% for i in range(5) %}
    INC LR3 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ;;
{% endfor %}
plane:
{% if out0_d3 > 128 %}
    SET LR5 LR14 ;;
block:
    {{ pixels('pixels_full', 'LR8', 128) }}
    DEC LR5 1 ;;
    BNE LR5 CR1 block ;;
{% endif %}
    {{ pixels('pixels_tail', 'LR9', 1 + (out0_d3 - 1) % 128) }}
    DEC LR15 1 ;;
    BNE LR15 CR0 plane ;;
    HALT ;;
