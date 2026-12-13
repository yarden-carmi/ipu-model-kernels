{# Keep one output-channel tile in ACC; stream weights one word ahead. #}
{% set paired = in0_d3 == 64 and in0_d2 % 2 == 0 and in0_d1 % 2 == 0 %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{src}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro half_loop(label, scalar, limit) %}
{{label}}:
    {{mac(scalar)}} ; INC {{scalar}} 1 ; {{load_weight()}} ; BLT.S {{scalar}} {{limit}} {{label}} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR7 CR0 ; SET LR14 {{cr.in0_d2}} ;;
token:
    SET LR4 CR0 ; SET LR5 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
{% if paired %}
    {# Both halves belong to this token's K range; load the packed row once. #}
    {{load_weight()}} ; SET LR2 LR8 ; SET LR6 {{cr.in0_d1}} ;;
    {{mac('CR1', true)}} ; SET LR12 {{cr.limit_offset}} ;;
    INC LR12 64 ;;
pair:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ; SET LR13 {{cr.limit_offset}} ;;
    {{load_weight()}} ; DEC LR3 1 ; INC LR13 2 ;;
    {{half_loop('lower_lane', 'LR3', cr.limit_offset)}}
    {{mac('LR3')}} ; INC LR3 1 ; {{load_weight()}} ;;
    {{half_loop('upper_lane', 'LR13', 'LR12')}}
    {{mac('LR13')}} ; INC LR13 1 ; INC LR2 1 ; DEC LR6 2 ;;
    BNE LR6 CR0 pair ;;
{% else %}
    {{load_weight()}} ; SET LR2 LR8 ; SET LR6 {{cr.in0_d1}} ;;
    {{mac('CR1', true)}} ; SET LR13 LR7 ; SET LR15 LR14 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SUB LR3 LR13 CR1 ; ADD LR12 LR13 {{cr.limit_offset}} ;;
    {{load_weight()}} ;;
lane:
    {{mac('LR3')}} ; INC LR3 1 ; {{load_weight()}} ; BLT.S LR3 LR12 lane ;;
    {{mac('LR3')}} ; INC LR3 1 ; DEC LR6 1 ; DEC LR15 1 ;;
{% if in0_d3 == 64 %}
{% if in0_d2 % 2 %}
    BEQ LR15 CR0 padded ;;
{% endif %}
    BEQ LR13 CR0 upper ;;
    SET LR13 CR0 ; INC LR2 1 ; B advance ;;
upper:
    INC LR13 64 ; B advance ;;
{% if in0_d2 % 2 %}
padded:
    SET LR13 CR0 ; INC LR2 1 ; B advance ;;
{% endif %}
{% else %}
    INC LR2 1 ;;
{% endif %}
advance:
{% if in0_d3 == 64 and in0_d2 % 2 %}
    BNE LR15 CR0 check_chunk ;;
    SET LR15 {{cr.in0_d2}} ;;
check_chunk:
{% endif %}
    BNE LR6 CR0 chunk ;;
{% endif %}
residual:
    LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; DEC LR5 1 ;;
    INC LR1 1 ; BNE LR5 CR0 tile ;;
    SET LR8 LR2{% if not paired %} ; SET LR7 LR13 ; SET LR14 LR15{% endif %} ;;
    DEC LR9 1 ; BNE LR9 CR1 token ;;
    HALT ;;
