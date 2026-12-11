{% set chunks = (out0_d1 + 127) // 128 %}
{% macro group(width, label) %}
    LD.MULT R1 LR2 {{ cr.in1 }} ; ADD LR10 LR13 LR5 ; SET LR4 LR7 ; SET LR11 CR0 ;;
{{ label }}:
    SET LR1 LR10 ; SET LR3 LR4 ;;
{% for x in range(width) %}
    # Scale the denominator into the normal range before reciprocal; restore the factor in ACC.
    MULT.EE LR3 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% for c in range(chunks) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR7 {{ cr.negative_max }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.channels_tail if c == chunks-1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if c == chunks-1 %}; INC LR3 {{ in1_d2 }}{% else %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
    ADD LR10 LR10 LR8 ; INC LR11 1 ; INC LR4 1 ;;
    BLT.S LR11 LR9 {{ label }} ;;
    INC LR2 1 ; INC LR5 {{ width * chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    SET LR6 CR0 ; SET LR1 CR0 ;;
{% for i in range(5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR7 ;;
{% for i in range(5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ;;
{% endfor %}
batch:
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% if out0_d3 > 4 %}
    INC LR14 {{ (out0_d3-1)//4 }} ;;
groups:
    {{ group(4, 'rows') }}
    DEC LR14 1 ;;
    BNE LR14 CR0 groups ;;
{% endif %}
    {{ group(1 + (out0_d3-1)%4, 'tail_rows') }}
    ADD LR13 LR13 LR12 ; INC LR6 1 ;;
    BLT.S LR6 LR15 batch ;;
    HALT ;;
