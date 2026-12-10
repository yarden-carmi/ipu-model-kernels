{# Two height elements occupy each input row when width is 64. #}
{% if in0_d3 == 64 %}
{% macro pairs(tag, count, mask) %}
    SET LR6 CR0 ; SET LR7 {{ cr.width_rem }} ; SET LR9 CR0 ;;
gather_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; INC LR9 1 ; INC LR3 1 ;;
    ADDBI LRD6 2 ; BLT.S LR9 {{ count }} gather_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
plane64:
    SET LR11 CR0 ;;
width64:
    SET LR3 LR12 ; SET LR4 CR0 ; SET LR5 {{ cr.width_step }} ;;
    ADDB LRD4 LR11 ;;
    {% if in0_d2 // 128 %}
    SET LR10 CR0 ;;
chunks64:
    {{ pairs('full64', cr.width, cr.active) }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} chunks64 ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {{ pairs('tail64', cr.tail_count_new, cr.height_tail) }}
    {% endif %}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.width }} width64 ;;
    ADD LR12 LR12 {{ cr.input_plane }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.plane_total }} plane64 ;;
    HALT ;;
{% else %}
{# Gather the packed source plane into output rows along dimension 2. #}
{% macro gather(tag, limit, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
gather_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_step }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; ADDB LRD4 {{ cr.width_rem }} ; ADD LR8 LR8 {{ cr.width_rem }} ; BLT.S LR8 LR1 no_carry_{{ tag }} ;;
    DEC LR8 128 ; INC LR3 1 ; ADDBI LRD4 -128 ;;
no_carry_{{ tag }}:
    BLT.S LR9 {{ limit }} gather_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR1 {{ cr.lanes }} ;;
    SUB LR1 LR1 {{ cr.width_rem }} ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
plane:
    SET LR15 LR12 ; SET LR14 CR0 ; SET LR11 CR0 ;;
width:
    SET LR3 LR15 ; SET LR8 LR14 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADDB LRD4 LR14 ;;
    {% if in0_d2 // 128 %}
    SET LR10 CR0 ;;
chunks:
    {{ gather('full', cr.lanes, cr.active) }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} chunks ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {{ gather('tail', cr.tail_count_new, cr.height_tail) }}
    {% endif %}
    INC LR14 1 ; INC LR11 1 ;;
    BLT.S LR14 {{ cr.lanes }} width_next ;;
    SET LR14 CR0 ; INC LR15 1 ;;
width_next:
    BLT.S LR11 {{ cr.width }} width ;;
    ADD LR12 LR12 {{ cr.input_plane }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.plane_total }} plane ;;
    HALT ;;
{% endif %}
