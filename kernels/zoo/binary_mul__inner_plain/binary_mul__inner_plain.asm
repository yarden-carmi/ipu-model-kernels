{% set ds = cr.full ~ '.L' %}
{% macro row(prefetch) %}
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.bias }} ; INC LR2 1 ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR2 {{ cr.plane_limit }} stream{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
plane:
    SET LR2 {{ cr.minus_one }} ;;
{% if s1_inner > 128 %}
stream:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    BLT.S LR3 {{ cr.limit }} next_plane ;;
    HALT ;;
next_plane:
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B plane ;;
