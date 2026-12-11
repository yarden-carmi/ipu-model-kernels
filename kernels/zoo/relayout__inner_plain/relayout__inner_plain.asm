{# Gather output rows in their packed physical order. #}
{% macro row(label, count, mask) %}
{% if in0_d0 <= 32 and 128 % in0_d0 == 0 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for b in range(in0_d0) %}
    {% if not loop.last %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.batch_rows }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    {% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR14 LR14 {{ cr.chunks }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    {% endif %}
    {% endfor %}
    SET LR3 LR14 ; BLT.S LR9 {{ count }} {{ label }} ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.batch_rows }} ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 {{ cr.batch_count }} {{ label }}_batch ;;
    SET LR8 CR0 ; ADD LR14 LR14 {{ cr.chunks }} ;;
    SET LR3 LR14 ;;
{{ label }}_batch:
    BLT.S LR9 {{ count }} {{ label }} ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
pixel:
    SET LR14 LR13 ; SET LR3 LR13 ; SET LR8 CR0 ;;
    SET LR11 CR0 ;;
{% if in0_d1 // 256 %}
group:
    SET LR10 CR0 ;;
group_row:
    {{ row('full_lane', cr.lanes, cr.active) }}
    INC LR10 1 ;; BLT.S LR10 {{ cr.group_rows }} group_row ;;
    INC LR11 1 ;; BLT.S LR11 {{ cr.group_count }} group ;;
{% endif %}
{% if in0_d1 % 256 %}
{% if in0_d0 * (in0_d1 % 256) // 128 %}
    SET LR10 CR0 ; SET LR1 CR0 ;; INC LR1 {{ in0_d0 * (in0_d1 % 256) // 128 }} ;;
tail_row:
    {{ row('tail_full_lane', cr.lanes, cr.active) }}
    INC LR10 1 ;; BLT.S LR10 LR1 tail_row ;;
{% endif %}
{% if (in0_d0 * (in0_d1 % 256)) % 128 %}
    SET LR1 CR0 ;; INC LR1 {{ (in0_d0 * (in0_d1 % 256) - 1) % 128 + 1 }} ;;
    {{ row('tail_lane', 'LR1', cr.out_tail) }}
{% endif %}
{% if in0_d0 * 2 - (in0_d0 * (in0_d1 % 256) + 127) // 128 %}
    SET LR10 CR0 ; SET LR1 CR0 ;; INC LR1 {{ in0_d0 * 2 - (in0_d0 * (in0_d1 % 256) + 127) // 128 }} ;;
zero_row:
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR10 1 ;; BLT.S LR10 LR1 zero_row ;;
{% endif %}
{% endif %}
    INC LR12 1 ; INC LR15 1 ; ADDBI LRD4 1 ;; BLT.S LR15 {{ cr.lanes }} no_wrap ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR13 1 ;;
no_wrap:
    BLT.S LR12 {{ cr.width }} pixel ;;
    HALT ;;
