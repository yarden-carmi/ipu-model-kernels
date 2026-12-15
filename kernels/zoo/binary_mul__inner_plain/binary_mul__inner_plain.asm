{% macro part(slot) %}
    SET LR4 {{ cr.indices0 }} ; SET LR5 {{ cr.indices1 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    SET LR6 {{ cr.indices0 }} ; SET LR7 {{ cr.indices1 }} ;;
    {% if slot %}ADDBI LRD6 {{ slot * 32 }} ;;{% endif %}
    {% for j in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if j > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
loop:
    {% for slot in range(4) %}{{ part(slot) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_row }} loop ;;
    HALT ;;
