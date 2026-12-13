{# The merge view walks the stored elements in order, skipping row padding.
   LR8:LR11 save its starting row and lane so every channel tile sees the same K values. #}
{% set aligned = s0_k % in0_d3 == 0 %}
{% macro load_weight() -%}
LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{load_weight()}} ; INC LR3 1{{extra}} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
tile:
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.in1}} ; SET LR2 LR8 ; SET LR7 {{cr.s0_k}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{load_weight()}} ; SET LR3 LR11 ;;
{% if aligned %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR12 ; B aligned_mac ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
{% endif %}
chunk:
{% if aligned %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR12 ;;
aligned_mac:
{% for group in range((in0_d3 + 31) // 32) %}
{% for lane in range(group * 32, [in0_d3, (group + 1) * 32] | min) %}
    {{mac(' ; SUB LR7 LR7 ' ~ cr.in0_d3 if lane == in0_d3 - 2 else (' ; INC LR2 1 ; BNE LR7 CR0 chunk' if lane == in0_d3 - 1 and in0_d3 > 1 else ''))}}
{% endfor %}
{% endfor %}
{% if in0_d3 == 1 %}
    INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
{% else %}
    LD.MULT R0 LR2 {{cr.in0}} ; ADD LR9 LR3 LR7 ;;
    DEC LR3 1 ; DEC LR9 2 ;;
    BLT.S LR9 {{cr.last_lane}} limit_ready ;;
    SET LR9 {{cr.last_lane}} ;;
limit_ready:
lane:
    {{mac(' ; DEC LR7 1 ; BLT.S LR3 LR9 lane')}}
    BEQ LR9 {{cr.last_lane}} advance ;;
    INC LR3 1 ; B finish ;;
advance:
    INC LR2 1 ; SET LR3 CR0 ; BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    {# The last MAC has already loaded the next tile's bias (or the guard row). #}
    DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 last_tile ;;
    {{store(cr.full)}}
    B tile ;;
last_tile:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR6 CR0 tile ;;
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 {% if not aligned %}; SET LR11 LR3{% endif %} ;;
    BNE LR10 CR0 row ;;
    HALT ;;
