    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    {% set group_rows = (4 * in0_d3 + 127) // 128 %}
    {% macro slot(s) %}
    {% set offset = s * in0_d3 % 128 %}
    {% set row = s * in0_d3 // 128 %}
    SET LR2 LR10 ; SET LR1 LR11 ; SET LR13 CR0 ;;
    {% if row %}INC LR2 {{ row }} ;;{% endif %}
    {% for i in range(s) %}ADD LR1 LR1 {{ cr.height }} ;;{% endfor %}
    DEC LR1 1 ;;
    SET LR3 CR0 ;; {% if offset // 16 %}INC LR3 {{ (offset // 16) * 16 }} ;;{% endif %}
slot_{{ s }}_{{ caller_id }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if offset + in0_d3 > 128 %}
    INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR14 ;;
    DEC LR2 1 ;;
    {% endif %}
    {% if offset % 16 == 0 %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% else %}
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ;;
    SET LR6 {{ cr.idx_lo }} ; SET LR7 {{ cr.idx_hi }} ;;
    ADDBI LRD4 {{ offset % 16 }} ;;
    {% for i in range((in0_d3 + 7) // 8) %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    NOP ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.src_stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.height }} slot_{{ s }}_{{ caller_id }} ;;
    {% endmacro %}
batch:
    SET LR10 LR8 ; SET LR11 LR9 ; SET LR12 CR0 ;;
    {% if in0_d1 // 4 %}
group:
    {% set caller_id = 'full' %}
    {% for s in range(4) %}{{ slot(s) }}{% endfor %}
    INC LR10 {{ group_rows }} ; INC LR12 1 ;;
    {% for i in range(4) %}ADD LR11 LR11 {{ cr.height }} ;;{% endfor %}
    BLT.S LR12 {{ cr.group_count }} group ;;
    {% endif %}
    {% set caller_id = 'tail' %}
    {% for s in range(in0_d1 % 4) %}{{ slot(s) }}{% endfor %}
    ADD LR8 LR8 {{ cr.batch_input }} ; ADD LR9 LR9 {{ cr.batch_output }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches_limit }} batch ;;
    HALT ;;
