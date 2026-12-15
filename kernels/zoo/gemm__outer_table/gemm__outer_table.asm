{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% set group = (128 // out0_d3) * out0_d3 %}
{% set blocks = (m + group - 1) // group %}
{% macro block(label, count, mask) %}
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{{label}}_pixel:
    SET LR3 LR1 ; SET LR10 CR0 {% if k <= 128 %}; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1{% endif %} ;;
    INC LR3 3 ;;
{{label}}_chunk:
    {% if k > 128 %}LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L {% if k > 128 %}; INC LR10 1 ; BLT.S LR10 {{cr.tiles}} {{label}}_chunk {% endif %} ;;
    INC LR4 1 ; INC LR7 1 ; BLT.S LR7 LR9 {{label}}_pixel ;;
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.MAX ;;
    {% if act_out0 == 'hardswish' and m > 1 %}
    SET LR10 CR0 ;; INC LR10 4 ; LD.MULT R0 LR10 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.neg}} ; ACTIVATE.QUANTIZE generic {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR0 ;;
    SET LR10 CR1 ;;
    {% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR10 ;;
    {% if not loop.last %}INC LR10 1 ;;{% endif %}
    {% endfor %}
    SET LR10 CR0 ;; INC LR10 4 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    SET LR10 CR1 ;;
    {% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD{{'.FIRST' if loop.first else ''}} {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 {% endif %} ;;
    {% if not loop.last %}INC LR10 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    {% if act_out0 == 'hardsigmoid' %}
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
    {% endif %}
    ACTIVATE.QUANTIZE {{'identity' if act_out0 == 'hardswish' and m > 1 else 'generic'}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; DEC LR1 1 ; SET LR8 CR0 ;;
    SET LR11 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR11 {% if i %}; INC LR11 1{% endif %} ;;
    {% endfor %}
    {% if act_out0 == 'hardswish' and m > 1 %}
    SET LR10 CR0 ;; INC LR10 6 ; LD.MULT R0 LR10 {{cr.neg}} ;;
    SET LR10 CR0 ;; INC LR10 4 ; MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR10 ;;
    {% endif %}
channel:
    SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ;;
    {% if blocks > 1 %}
    {{number('LR9', group - 1)}}
full_block:
    {{block('full', group, cr.full ~ '.H')}}
    INC LR6 1 ; BLT.S LR6 {{cr.empty}} full_block ;;
    {% endif %}
    {{number('LR9', m - (blocks - 1) * group - 1)}}
    {{block('last', m - (blocks - 1) * group, cr.last ~ '.L')}}
    {{number('LR12', 3 + 3 * ((k + 127) // 128))}}
    ADD LR1 LR1 LR12 ; INC LR8 1 ; BLT.S LR8 {{cr.tail}} channel ;;
    HALT ;;
