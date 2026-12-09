{# Gather one output height row from the packed width-lane input. #}
{% macro row(n, tag, mask, limit) %}
    SET LR6 LR14 ; SET LR7 LR15 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR4 LR13 ;;
    INC.MODP2 LR4 CR0 7 ; INC LR3 1 ;;
{% if in0_d3 % 128 == 0 %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
{% if n > 2 %}    INC LR4 {{ n - 3 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if n > 2 %}
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADDBI LRD8 1 ; INC LR3 1 ; BLT.S LR3 LR4 gather_{{ tag }} ;;
{% endif %}
    ADDBI LRD8 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.step }} ;;
{% else %}
gather_{{ tag }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.step }} ;;
    ADDBI LRD8 1 ;;
{% if in0_d3 % 128 %}
    INC LR4 {{ in0_d3 % 128 }} ; ADDBI LRD6 {{ in0_d3 % 128 if in0_d3 % 128 < 128 else 0 }} ;;
    BLT.S LR4 {{ cr.wrap }} no_wrap_{{ tag }} ;;
    DEC LR4 128 ; ADDBI LRD6 -128 ; INC LR2 1 ;;
no_wrap_{{ tag }}:
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ limit }} gather_{{ tag }} ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR5 CR0 ;;
plane:
    SET LR12 LR11 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
width:
    SET LR2 LR12 ; SET LR10 CR0 ;;
{% if in0_d2 >= 128 %}
height:
    {{ row(128, 'full', cr.active, cr.wrap) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.height_limit }} height ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ row(in0_d2 % 128, 'tail', cr.tail, cr.tail_last) }}
{% endif %}
    ADDBI LRD14 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.width_limit }} more_width ;;
    B plane_end ;;
more_width:
    BNE LR14 {{ cr.lane_wrap }} width ;;
    SET LR14 CR0 ; SET LR15 CR0 ; INC LR12 1 ; B width ;;
plane_end:
    ADD LR11 LR11 {{ cr.plane_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.plane_limit }} plane ;;
    HALT ;;
