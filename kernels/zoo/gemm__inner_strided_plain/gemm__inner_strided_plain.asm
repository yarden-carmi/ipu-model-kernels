{# Each lane accumulates one output channel; broadcast A directly from R0. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(next='', branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 {{next}} {{branch}} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR10 {{cr.s0_m}} ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
    DEC LR5 1 {% if s0_k % in0_d3 == 0 %}; DEC LR1 1{% endif %} ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR1 ; SET LR3 LR11 ; {{weight()}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% if s0_k % in0_d3 == 0 %}
    SET LR9 {{cr.chunks}} ; SET LR7 {{cr.lane_limit}} ;;
    DEC LR7 1 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR3 LR11 ;;
    {{weight()}} ; DEC LR9 1 ;;
{% if in0_d3 <= 32 %}
{% for i in range(in0_d3) %}
    {{mac('' if loop.last else ' ; ' ~ weight())}}
{% endfor %}
{% else %}
lane:
    {{mac(' ; ' ~ weight(), ' ; BLT.S LR3 LR7 lane')}}
    {{mac()}}
{% endif %}
    BNE LR9 CR0 chunk ;;
{% else %}
    SET LR9 {{cr.s0_k}} ;;
load_input:
    LD.MULT R0 LR2 {{cr.in0}} ;;
scalar:
    {{weight()}} ;;
    {{mac(' ; DEC LR9 1', ' ; BLT.S LR3 ' ~ cr.lane_limit ~ ' scalar_next')}}
    INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; BEQ LR9 CR0 residual ;;
    B load_input ;;
scalar_next:
    BNE LR9 CR0 scalar ;;
residual:
{% endif %}
    LD.MULT R0 LR5 {{cr.in1}} ; INC LR5 1 ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
    {{store(cr.full)}}
    B tile ;;
tail:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR6 CR0 tile ;;
{% endif %}
    SET LR1 LR2 ; DEC LR10 1 ;;
{% if s0_k % in0_d3 %}
    SET LR11 LR3 ;;
{% endif %}
    BNE LR10 CR0 row ;;
    HALT ;;
