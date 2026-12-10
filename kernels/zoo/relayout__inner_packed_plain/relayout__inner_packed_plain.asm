{# Each source group contains two consecutive width vectors. #}
{% macro vector(tag, second) %}
    SET LR3 LR12 ; SET LR4 CR0 ; SET LR5 {% if second %}{{ cr.second_lane }}{% else %}CR0{% endif %} ;;
    {% if second %}ADD LR3 LR3 {{ cr.second_row }} ;{% endif %} SET LR9 {% if second %}{{ cr.second_lane_count }}{% else %}CR0{% endif %} ;;
    {% if in0_d3 // 128 %}
    SET LR11 CR0 ;;
chunk_{{ tag }}:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
lane_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR9 1 ;;
    INC LR10 1 ;;
    {% if second and in0_d3 % 128 %}
    BLT.S LR9 LR1 no_carry_{{ tag }} ;;
    SET LR9 CR0 ; SET LR5 CR0 ; INC LR3 1 ;;
no_carry_{{ tag }}:
    {% endif %}
    BLT.S LR10 LR1 lane_{{ tag }} ;;
    {% if not second or in0_d3 % 128 == 0 %}INC LR3 1 ; SET LR5 CR0 ; SET LR9 CR0 ;{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.width_chunks_new }} chunk_{{ tag }} ;;
    {% endif %}
    {% if in0_d3 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
tail_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR9 1 ;;
    INC LR10 1 ;;
    {% if second %}
    BLT.S LR9 LR1 tail_no_carry_{{ tag }} ;;
    SET LR9 CR0 ; SET LR5 CR0 ; INC LR3 1 ;;
tail_no_carry_{{ tag }}:
    {% endif %}
    BLT.S LR10 {{ cr.width_remainder }} tail_{{ tag }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; DEC LR2 1 ;;
plane:
    {% if in0_d2 // 2 %}
    SET LR13 CR0 ;;
pair:
    {% if in0_d3 == 64 %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; SET LR4 LR8 ; SET LR5 LR11 ;;
    SET LR6 LR8 ; SET LR7 LR11 ;;
    {% for i in range(8) %}
    {% if i %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 LR8 ; SET LR5 LR11 ;;
    ADDBI LRD4 64 ; SET LR6 LR8 ; SET LR7 LR11 ;;
    {% for i in range(8) %}
    {% if i %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% else %}
    {{ vector('first', false) }}
    {{ vector('second', true) }}
    {% endif %}
    ADD LR12 LR12 {{ cr.group_rows_actual }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.pair_total }} pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ vector('odd', false) }}
    ADD LR12 LR12 {{ cr.group_rows_actual }} ;;
    {% endif %}
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.plane_total }} plane ;;
    HALT ;;
