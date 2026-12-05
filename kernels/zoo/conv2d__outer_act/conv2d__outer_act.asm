{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set ib = (cin + 127) // 128 %}
{% macro offset(reg, v) %}
{% for i in range(0, v|abs, 255) %}
    {{ 'INC' if v > 0 else 'DEC' }} {{reg}} {{[255, v|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ;;
    {{offset('LR4', -padding)}}
channel:
    SET LR3 CR0 ; SET LR13 CR0 ;;
    {{offset('LR3', -padding)}}
    {{offset('LR13', -padding*(w+1)*ib)}}
    SET LR5 CR0 ;;
newrow:
    SET LR6 LR2 ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
    SET LR14 CR0 ;;
pixel:
    SET LR6 LR2 ; SET LR8 LR3 ; SET LR10 LR13 ;;
    INC LR6 2 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    {{offset('LR15', in0_d2)}}
ky:
    SET LR9 LR4 ; SET LR7 LR10 ; SET LR12 CR0 ;;
kx:
    BLT.S LR8 CR0 skip ;;
    BGE.S LR8 LR15 skip ;;
    BLT.S LR9 CR0 skip ;;
    BGE.S LR9 {{cr.iw}} skip ;;
{% for b in range(ib) %}
    LD.MULT R0 LR7 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR5 {{full}} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR5 {{full}} ; INC LR6 1 {% if not loop.last %}; INC LR7 1{% endif %} ;;
{% endfor %}
    {{offset('LR7', 1-ib)}}
    B tap_done ;;
skip:
    {{offset('LR6', 2*ib)}}
tap_done:
    INC LR9 1 ; INC LR12 1 ; {{'INC LR7 '~ib}} ;;
    BLT.S LR12 {{cr.kw}} kx ;;
    INC LR8 1 ; INC LR11 1 ;;
    {{offset('LR10', w*ib)}}
    BLT.S LR11 {{cr.kh}} ky ;;
    INC LR5 1 ;;
    {{offset('LR4', stride)}}
    {{offset('LR13', stride*ib)}}
    BLT.S LR4 {{cr.endx}} next_pixel ;;
    SET LR4 CR0 ;;
    {{offset('LR4', -padding)}}
    {{offset('LR13', stride*ib*(w-out0_d3))}}
    {{offset('LR3', stride)}}
next_pixel:
    BGE.S LR3 {{cr.endy}} end_channel ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR5 LR15 pixel ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; SET LR5 CR0 ;;
    INC LR1 1 ; B newrow ;;
end_channel:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    SET LR15 {{cr.wrows}} ;;
    LD.MULT.CYCLIC LR15 {{cr.weights}} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    {{offset('LR2', 2+2*kh*kw*ib)}}
    SET LR4 CR0 ;;
    {{offset('LR4', -padding)}}
    BLT.S LR2 {{cr.wrows}} channel ;;
    HALT ;;
