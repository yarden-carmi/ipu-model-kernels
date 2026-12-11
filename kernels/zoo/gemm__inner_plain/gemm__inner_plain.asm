{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(more, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR3 1{% if more %} ; {{weight()}} ; BLT.S LR3 LR7 lane{% endif %}{{branch}} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR10 {{cr.in0_d0}} ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR7 CR0 ;;
    DEC LR15 1 ; INC LR7 125 ;;
batch:
    SET LR11 {{cr.in0_d1}} ; SET LR8 LR14 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ; {{weight()}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; DEC LR2 1 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
{% if s0_k % 128 %}
    SET LR7 CR0 ;;
    INC LR7 125 ;;
    BNE LR9 CR0 prepare ;;
{% if s0_k % 128 == 1 %}
    {{weight()}} ; SET LR3 LR15 ; B last_lane ;;
{% else %}
    SET LR7 CR0 ;;
{% if s0_k % 128 == 2 %}
    DEC LR7 1 ;;
{% else %}
    INC LR7 {{s0_k % 128 - 3}} ;;
{% endif %}
{% endif %}
prepare:
{% endif %}
    {{weight()}} ; SET LR3 LR15 ;;
lane:
    {{mac(true)}}
last_lane:
    {{mac(false, ' ; BNE LR9 CR0 chunk')}}
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qr}} ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
{% endif %}
    {{store(cr.full)}}
{% if s0_n % 128 %}
    B advance ;;
tail:
    {{store(cr.tail)}}
advance:
{% endif %}
    INC LR5 1 ; BNE LR6 CR0 tile ;;
    ADD LR8 LR8 {{cr.input_stride}} ; DEC LR11 1 ;;
    BNE LR11 CR0 row ;;
    ADD LR14 LR14 {{cr.chunks}} ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
