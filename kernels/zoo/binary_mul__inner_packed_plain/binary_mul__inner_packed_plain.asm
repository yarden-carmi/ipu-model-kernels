{% set pack = [2, [1, 128 // in0_d3] | max] | min %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR6 CR0 ;;
column:
    SET LR7 LR1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; ADDB LRD8 LR6 ;;
    SET LR12 CR0 ;;
{% macro row(second) %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR7 1 ;;
{% if second %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADDBI LRD8 {{ in0_d3 }} ; ADDBI LRD10 1 ;;
    ADDBI LRD8 -{{ in0_d3 }} ; ADDBI LRD10 1 ; INC LR12 1 ;;
{% else %}
    ADDBI LRD10 1 ; INC LR12 1 ;;
{% endif %}
{% endmacro %}
{% if in0_d2 // pack > 0 %}
gather:
    {{ row(pack == 2) }}
    {% if in0_d2 % pack %}
    BEQ LR12 {{ cr.plane }} gathered ;;
    {% else %}
    BLT.S LR12 {{ cr.plane }} gather ;;
    {% endif %}
{% endif %}
{% if in0_d2 % pack %}
    {# For an odd height, stop after the complete pairs. #}
    {% if in0_d2 // pack > 0 %}
    SET LR13 {{ cr.plane }} ; DEC LR13 1 ; BLT.S LR12 LR13 gather ;;
    {% endif %}
    {{ row(false) }}
{% endif %}
gathered:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR6 1 ;;
    INC LR2 1 ; BLT.S LR6 {{ cr.in0_d3 }} column ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR3 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 next_channel ;;
    INC LR4 1 ;;
next_channel:
    BLT.S LR3 {{ cr.in0_d1 }} channel ;;
    HALT ;;
