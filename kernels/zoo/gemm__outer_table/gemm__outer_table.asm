{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ; DEC LR7 1 ;;
    {% if out0_d2 > 2 %}{{number('LR13', (out0_d2 + 1) // 2 - 2)}}{% endif %}
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR11 {% if i %}; INC LR11 1{% endif %} ;;
    {% endfor %}
channel:
    SET LR3 LR1 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L {% if s0_k > 128 %}; INC LR10 1 ; BLT.S LR10 {{cr.tiles}} chunk{% endif %} ;;
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ; SET LR10 CR1 ;;
    LD.MULT R0 LR10 {{cr.neg}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR10 {{cr.neg}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE generic {{cr.full}}.L {{cr.qf_in1}}.L {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ;;
    {% if out0_d2 > 2 %}
row:
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.outmask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ; INC LR5 1 ; INC LR7 1 ; INC LR6 1 ; BLT.S LR6 LR13 row ;;
    {% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.outmask}}.H {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; INC LR5 1 ;;
    {{number('LR12', 3 + 3 * ((s0_k + 127) // 128))}}
    ADD LR1 LR1 LR12 ; INC LR8 1 ; BLT.S LR8 {{cr.channels}} channel ;;
    HALT ;;
