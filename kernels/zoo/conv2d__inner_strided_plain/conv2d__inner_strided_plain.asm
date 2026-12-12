{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qa = cr.qf_addends ~ '.L' %}
{% macro store(label) %}
    {% if out0_d2 % 128 and out0_d2 > 128 %}
    BEQ LR4 CR1 {{label}}_tail ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; B {{label}}_stored ;;
{{label}}_tail:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if out0_d2 % 128 else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
{{label}}_stored:
{% endmacro %}
{% macro addend(first, reg, idx) %}
    LD.MULT {{reg}} LR10 {{cr.addends}} ; INC LR10 1 ;;
    MULT.VE {{idx}} CR1 0 LR0 {{full}} {{qa}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT {{reg}} LR10 {{cr.addends}} ; INC LR10 1 ;;
    MULT.VE {{idx}} CR1 0 LR0 {{full}} {{qa}} ; ACC.ADD ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 {{cr.tiles}} ;;
    SUB LR10 LR0 CR1 ;;
prefix:
    {{addend(true, 'R0', 'LR0')}}
    {{store('prefix')}}
    INC LR1 1 ; DEC LR4 1 ; BNE LR4 CR1 prefix_more ;;
    SET LR4 {{cr.tiles}} ;;
prefix_more:
    BLT.S LR1 {{cr.prefix_rows}} prefix ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
pixel:
    SET LR4 {{cr.tiles}} ; SUB LR6 LR0 CR1 ;;
tile:
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ; SUB LR5 LR2 CR1 ; SET LR8 {{cr.s0_kw}} ;;
    {{addend(true, 'R1', 'LR9')}}
column:
    LD.MULT R0 LR5 {{cr.in0}} ; INC LR5 1 ; SUB LR7 LR3 CR1 ;;
    {% for y in range(s0_kh) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 {% if loop.last %}; DEC LR8 1 ; BNE LR8 CR1 column{% endif %} ;;
    {% endfor %}
    DEC LR6 1 ;;
    {{store('patch')}}
    INC LR1 1 ; DEC LR4 1 ; BNE LR4 CR1 tile ;;
    INC LR2 {{s0_stride}} ;;
    BLT.S LR2 {{cr.xstop}} pixel ;;
    SET LR2 CR0 ; INC LR3 {{s0_stride}} ;;
    BLT.S LR3 {{cr.ystop}} pixel ;;
    HALT ;;
