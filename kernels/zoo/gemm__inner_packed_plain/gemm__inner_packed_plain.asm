{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    DEC LR10 1 ;;
    {{number('LR14', (in0_d1 - 1) * ((in0_d2 + 1) // 2))}}
    {{number('LR15', in0_d0 - 1)}}
batch:
    SET LR11 CR0 ;;
pair:
    SET LR4 CR0 ; SET LR12 CR0 ;;
    SET LR9 {{cr.pixels}} ;;
{% if in0_d2 % 2 %}
    BLT.S LR11 {{cr.pairs}} pair_ready ;;
    {{number('LR9', in0_d3 - 1)}}
pair_ready:
{% endif %}
pixel:
    SET LR3 LR10 ; SET LR6 LR1 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
channel:
    MULT.RC.VE LR0 LR4 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.plane}} ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ; INC LR7 1 ; BLT.S LR7 {{cr.klast}} channel ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.in1}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR4 1 ; INC LR12 1 ; BLT.S LR12 LR9 pixel ;;
    INC LR1 1 ; INC LR11 1 ; BLT.S LR11 {{cr.pairs}} pair ;;
    ADD LR1 LR1 LR14 ; INC LR13 1 ; BLT.S LR13 LR15 batch ;;
    HALT ;;
