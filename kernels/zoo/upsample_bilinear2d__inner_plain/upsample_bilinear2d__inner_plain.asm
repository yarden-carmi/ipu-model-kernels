{% set qin = cr.qf_in0 ~ '.L' %}
{% set qout = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_out ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set double_x = ow == 2 * in0_d3 %}
{% set double_y = oh == 2 * in0_d2 %}
{% set center = cr.center if double_x else cr.in0 %}
{% set neighbor = cr.neighbor if double_x else cr.in0 %}

{# Keep the reshape pass from the packed kernel, but gather the two
   horizontal routes separately, without rounding an interpolated sum. #}
{% macro route(lo, hi, adjacent, base) %}
    SET LR0 {{ lo }} ; SET LR1 {{ hi }} ; SET LR2 LR10 ;;
    SET LR3 LR11 ;;
{% for i in range((ow + 7) // 8) %}
    MULT.VE LR5 {{ cr.route_scale }} 0 LR5 {{ ds }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 0 {% if i == 0 and adjacent %}; ADDBI LRD0 -4 {% elif i == 1 and adjacent %}; SET LR0 LR8 ; SET LR1 LR9 ; ADDBI LRD2 8 {% elif i > 0 %}; ADDBI LRD0 4 ; ADDBI LRD2 8 {% endif %}{% if loop.last and not adjacent %}; ACTIVATE.QUANTIZE identity {{ ds }} {{ qin }} {{ base }} LR4 {% endif %} ;;
{% endfor %}
{% if adjacent %}
    SET LR1 LR12 ; SET LR3 LR13 ;;
    MULT.VE LR5 {{ cr.route_scale }} 0 LR5 {{ ds }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 7 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qin }} {{ base }} LR4 ;;
{% endif %}
{% endmacro %}

{% macro emit() %}
    LD.MULT R0 LR4 {{ center }} ;;
{% if double_x or double_y %}
    MULT.VE LR5 {{ cr.w9 }} 0 LR5 {{ ds }} {{ qin }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ neighbor }} ;;
    MULT.VE LR5 {{ cr.w3 }} 0 LR5 {{ ds }} {{ qin }} ; ACC.ADD ; LD.MULT R0 LR1 {{ center }} ;;
    MULT.VE LR5 {{ cr.w3 }} 0 LR5 {{ ds }} {{ qin }} ; ACC.ADD ; LD.MULT R0 LR1 {{ neighbor }} ;;
    MULT.VE LR5 {{ cr.w1 }} 0 LR5 {{ ds }} {{ qin }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qout }} {{ cr.out0 }} LR7 ;;
{% else %}
    MULT.VE LR5 CR1 0 LR5 {{ ds }} {{ qin }} ; ACC.ADD.FIRST ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qout }} {{ cr.out0 }} LR7 ;;
{% endif %}
{% endmacro %}

    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
plane:
{% if double_x %}
    SET LR4 CR0 ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    {{ route(cr.c_lo, cr.c_hi, false, center) }}
    {{ route('LR8', 'LR9', true, neighbor) }}
    INC LR4 1 ;;
    BLT.S LR15 LR4 gather_end ;;
    B gather ;;
gather_end:
    SET LR4 CR0 ;;
{% endif %}
    SET LR2 CR0 ;;
row:
    SET LR1 LR4 ;;
{% if double_y %}
    BEQ LR2 CR0 top ;;
    DEC LR1 1 ;;
top:
{% endif %}
    {{ emit() }}
{% if double_y %}
    SET LR1 LR4 ; BEQ LR2 LR15 bottom ;;
    INC LR1 1 ;;
bottom:
    {{ emit() }}
{% endif %}
    INC LR4 1 ; INC LR2 1 ;;
    BLT.S LR15 LR2 plane_end ;;
    B row ;;
plane_end:
    BLT.S {{ 'LR6' if double_x else 'LR4' }} LR14 plane ;;
    HALT ;;
