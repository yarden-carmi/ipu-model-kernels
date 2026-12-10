{% macro gather(count, mask) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_step }} ;;
    {% for block in range((count + 31) // 32) %}
    {% for i in range([32, count - 32 * block] | min) %}
    {% set pos = 32 * block + i %}
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if pos %} ; ADDBI LRD6 1{% endif %}{% if pos + 1 < count %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.source_step }}{% else %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR7 CR0 ; SET LR6 CR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ;;
batch:
    SET LR12 LR1 ; SET LR11 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR14 CR0 ; SET LR7 CR0 ;;
channel:
    SUB LR3 LR12 {{ cr.source_step }} ; SET LR6 CR0 ;;
    {% if 0 < in0_d2 // 128 <= 3 %}
    {% for chunk in range(in0_d2 // 128) %}
    {{ gather(128, 'CR15') }}
    {% endfor %}
    {% elif in0_d2 // 128 %}
    SET LR10 CR0 ;;
width:
    {{ gather(128, 'CR15') }}
    INC LR10 1 ; BLT.S LR10 {{ cr.width_chunks }} width ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, cr.width_tail) }}
    {% endif %}
    ADDBI LRD4 1 ; INC LR11 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.lanes }} same_chunk ;;
    INC LR12 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
same_chunk:
    BLT.S LR11 {{ cr.height }} channel ;;
    ADD LR1 LR1 {{ cr.source_plane }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
