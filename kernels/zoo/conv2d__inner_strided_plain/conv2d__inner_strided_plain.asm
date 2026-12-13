{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set act_out0 = act_out0 | default('identity') %}
{% macro addends(first=false, store=true) %}
    LD.MULT.CYCLIC LR7 {{cr.addends}} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR7 {{cr.addends}} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if store %} ; SET LR10 LR2 ; ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ; INC LR2 1{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
prefix:
    {{addends(true)}}
    BLT.S LR2 {{cr.prefix_end}} prefix ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
pixel:
    SET LR1 CR0 ;;
    DEC LR1 1 ;;
block:
    {{addends(true, false)}}
    SET LR3 LR4 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;
tap_x:
    LD.MULT R0 LR3 {{cr.in0}} ; SET LR6 LR5 ;;
    {% for y in range(s0_kh) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 {% if not loop.first %}; INC LR6 1{% endif %} ;;
    {% if not loop.last %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;
    {% else %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR3 1 ; INC LR8 1 ;;
    {% endif %}
    {% endfor %}
    {% if s0_kw > 1 %}
    BGE.S LR8 {{cr.full}}.H finish ;;
    LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ; B tap_x ;;
    {% endif %}
finish:
    SET LR10 LR2 ; ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ; INC LR2 1 ; BLT.S LR1 {{cr.weights_last}} block ;;
    INC LR4 {{s0_stride}} ;;
    BLT.S LR4 {{cr.xlimit}} pixel ;;
    SET LR4 CR0 ; INC LR5 {{s0_stride}} ;;
    BLT.S LR5 {{cr.ylimit}} pixel ;;
    BGE.S LR2 {{cr.padded_rows}} done ;;
padding:
    SET LR10 LR2 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.padded_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ; INC LR2 1 ;;
    BLT.S LR2 {{cr.padded_rows}} padding ;;
done:
    HALT ;;
