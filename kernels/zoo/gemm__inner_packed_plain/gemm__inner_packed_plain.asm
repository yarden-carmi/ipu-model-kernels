{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro chunk(label, count, limit) %}
{{label}}_setup:
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.tiles}} ; DEC LR9 1 ;;
{% if count > 1 %}
{{label}}_mac:
    MULT.RC.VE LR0 LR9 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.tiles}} ; INC LR9 1 ; BLT.S LR9 {{limit}} {{label}}_mac ;;
{% endif %}
    MULT.RC.VE LR0 LR9 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR9 1{% if count == 128 %} ; DEC LR7 1 ; BNE LR7 CR1 {{label}}_setup{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR5 {{cr.tiles}} tile ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
channel:
    SET LR5 CR0 ;;
tile:
    SUB LR2 LR5 {{cr.tiles}} ; SET LR3 LR4 ; SET LR7 {{cr.full_chunks}} ;;
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
{% if s0_k >= 128 %}{{chunk('full',128,cr.full_limit)}}{% endif %}
{% if s0_k % 128 %}{{chunk('partial',s0_k % 128,cr.partial_limit)}}{% endif %}
    LD.MULT R0 LR6 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ;;
{% if out0_d2 * out0_d3 > 128 and (out0_d2 * out0_d3) % 128 %}
    ADD LR8 LR5 CR1 ;;
    BEQ LR8 {{cr.tiles}} tail ;;
    {{store(cr.full)}}
tail:
{% endif %}
    {{store(cr.tail)}}
    SET LR4 LR3 ;;
    BLT.S LR6 {{cr.end}} channel ;;
    HALT ;;
