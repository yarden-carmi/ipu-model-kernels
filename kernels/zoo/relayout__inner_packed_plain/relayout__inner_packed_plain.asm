{# Gather two heights from each packed input group. #}
{% macro pair(tag, limit) %}
{% if in0_d3 <= 64 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 {{ cr.tail_params }}.L ; ADDBI LRD6 1 ;;
    ADDBI LRD4 {{ -in0_d3 }} ; ADDBI LRD6 1 ; ADD LR3 LR3 {{ cr.width_stride }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ; BLT.S LR1 {{ limit }} {{ tag }}_pairs ;;
{% else %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR14 LR3 {{ cr.odd_params }}.L ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    BLT.S LR13 {{ cr.odd_params }}.H {{ tag }}_low ;;
    INC LR14 1 ; ADDB LRD4 {{ cr.tail_params }}.L ;;
    ADDBI LRD4 -128 ; B {{ tag }}_load ;;
{{ tag }}_low:
    ADDB LRD4 {{ cr.tail_params }}.L ;;
{{ tag }}_load:
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR3 LR3 {{ cr.width_stride }} ;;
    SET LR4 CR0 ; SET LR5 CR0 ; ADDBI LRD6 1 ;;
    ADDB LRD4 LR13 ;;
    INC LR1 1 ; BLT.S LR1 {{ limit }} {{ tag }}_pairs ;;
{% endif %}
{% endmacro %}
{% macro gather(n, mask, tag, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
{% if n // 2 %}
{% if in0_d3 <= 64 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% endif %}
{{ tag }}_pairs:
    {{ pair(tag, limit) }}
{% endif %}
{% if n % 2 %}
{% if in0_d3 > 64 or n // 2 == 0 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
plane_loop:
    SET LR8 CR0 ; SET LR9 LR10 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR13 CR0 ;;
width_loop:
    SET LR3 LR9 ;;
{% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
full_chunk:
    {{ gather(128, cr.active, 'gather_full', cr.full_params ~ '.H') }}
    INC LR12 1 ; BLT.S LR12 {{ cr.full_params }}.L full_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, cr.height_tail, 'gather_tail', cr.tail_params ~ '.H') }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.width_last }} advance ;;
    ADD LR10 LR10 {{ cr.plane }} ; INC LR11 1 ; BLT.S LR11 {{ cr.planes_last }} plane_loop ;;
    HALT ;;
advance:
    ADDBI LRD4 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.lane_last }} width_loop ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    INC LR9 1 ; B width_loop ;;
