{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.tail ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% set wstep = 3 * chunks + 2 %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
    SET LR10 CR0 ;;
    {{number('LR15', in0_d0)}}
batch:
    SET LR11 CR0 ;;
    {{number('LR14', n)}}
channel:
    SET LR9 LR10 ;;
    {{number('LR12', out0_d2)}}
yrow:
    {{number('LR8', (out0_d3 + 127) // 128)}}
xblock:
    SET LR6 CR0 ;;
    {{number('LR7', 127)}}
    {% if out0_d3 % 128 %}
    BNE LR8 CR1 xcount_ready ;;
    {{number('LR7', out0_d3 % 128 - 1)}}
xcount_ready:
    NOP ;;
    {% endif %}
pixel:
    SET LR4 LR11 ; SET LR3 LR9 ;;
    INC LR4 2 ;;
    {{number('LR2', chunks)}}
    LD.MULT R0 LR3 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR6 {{full}} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR6 {{full}} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR6 {{full}} ; INC LR4 1 ; INC LR3 1 ; DEC LR2 1 ;;
    BEQ LR2 CR0 pixel_done ;;
kloop:
    LD.MULT R0 LR3 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR6 {{full}} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR6 {{full}} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR6 {{full}} ; INC LR4 1 ; INC LR3 1 ; DEC LR2 1 ; BNE LR2 CR1 kloop ;;
pixel_done:
    SET LR9 LR3 ; INC LR6 1 ; BLT.S LR6 LR7 pixel ;;
    LD.MULT R0 LR11 {{cr.w}} ; SET LR4 LR11 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT R0 LR4 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
    {% if act_out0 == 'hardsigmoid' %}
    {{number('LR1', 4)}}
    LD.MULT R0 LR1 {{cr.neg}} ; SET LR2 CR0 ;;
    INC LR2 32 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ; SET LR1 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
    {% endif %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX ;;
    {% if act_out0 == 'hardswish' %}
    INC LR1 2 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
    {% endif %}
    {% if out0_d3 % 128 %}
    BEQ LR8 CR1 last_store ;;
    {% endif %}
    ACTIVATE.QUANTIZE generic {{full}} {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR8 1 ; BNE LR8 CR0 xblock ;;
    {% if out0_d3 % 128 %}
    B row_done ;;
last_store:
    ACTIVATE.QUANTIZE generic {{cr.spatial_tail}}.L {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ;;
row_done:
    {% endif %}
    DEC LR12 1 ; BNE LR12 CR1 yrow ;;
    {{number('LR1', wstep)}}
    ADD LR11 LR11 LR1 ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
    {{number('LR1', in0_d2 * in0_d3 * chunks)}}
    ADD LR10 LR10 LR1 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    NOP ;; NOP ;; NOP ;; HALT ;;
