{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(lane, first=false) %}
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{full}} {{qi}} ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ; BNE LR5 CR0 tile ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR1 CR0 ;;
    SET LR9 {{cr.s0_m}} ;;
    DEC LR8 1 ; DEC LR1 1 ;;
token:
    SET LR4 CR0 ; SET LR5 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    {{weight()}} ; SET LR2 LR8 ; SET LR6 {{cr.chunks}} ;;
    {{mac('CR1', true)}} ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ; INC LR2 1 ;;
    {{weight()}} ; DEC LR3 1 ;;
    # Use the loaded activation row for all its lanes. Each weight load feeds the next MAC.
{% if in0_d3 > 1 %}
lane:
    {{mac('LR3')}} ; INC LR3 1 ; {{weight()}} ; BLT.S LR3 {{cr.lane_limit}} lane ;;
{% endif %}
    {{mac('LR3')}} ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
    LD.MULT R0 LR1 {{cr.in1}} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR5 1 ;;
{% if s0_n % 128 %}
    BEQ LR5 CR0 tail ;;
    {{store(full)}}
tail:
    {{store(cr.tail ~ '.L')}}
{% else %}
    {{store(full)}}
{% endif %}
    SET LR8 LR2 ; DEC LR9 1 ; BNE LR9 CR1 token ;;
    HALT ;;
