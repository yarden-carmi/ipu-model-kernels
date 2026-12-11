{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR1 ; INC LR4 1{% endmacro %}
{% macro chunk(label, last, more) %}
    LD.MULT R0 LR7 {{cr.in0}} ; SET LR3 LR10 ; INC LR7 1 ;;
{% if last != 0 %}
{{label}}_lane:
    MULT.RC.VE LR1 LR3 0 LR1 {{full}} {{qi}} ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BNE LR3 {{last}} {{label}}_lane ;;
{% endif %}
    MULT.RC.VE LR1 LR3 0 LR1 {{full}} {{qi}} ; ACC.ADD ; INC LR3 1{% if more %} ; {{loadw()}}{% endif %}{% if label == 'full' %} ; DEC LR8 1 ; BNE LR8 CR1 full_chunk{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR1 ; SET LR10 CR0 ;;
    DEC LR10 1 ; DEC LR2 1 ;;
    DEC LR0 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.blocks}} ;;
    DEC LR4 1 ;;
block:
    SET LR7 LR0 ; {{loadw()}} ; INC LR2 1 ;;
{% if s0_k > 128 %}
    SET LR8 {{cr.chunks}} ;;
    DEC LR8 1 ;;
{% endif %}
    MULT.RC.VE LR1 CR1 0 LR1 {{full}} {{qi}} ; ACC.ADD.FIRST ; {{loadw()}} ;;
{% if s0_k > 128 %}
full_chunk:
    {{chunk('full', cr.last_full, true)}}
{% endif %}
    {{chunk('last', cr.last_lane if s0_k % 128 != 1 else 0, false)}}
    LD.MULT R0 LR2 {{cr.in1}} ;;
    MULT.VE LR1 CR1 0 LR1 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR1 tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{qo}} {{cr.out0}} LR2 ; DEC LR6 1 ; BNE LR6 CR1 block ;;
advance:
    ADD LR0 LR0 {{cr.chunks}} ; INC LR5 1 ; BLT.S LR5 {{lr.s0_m}} row ;;
    HALT ;;
{% if s0_n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR2 ; B advance ;;
{% endif %}
