{% macro copyrow(upper) %}
    INC LR1 1 ;;
{% if in0_d1 == 1 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
{% if upper %}
    ADDBI LRD6 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 {{ cr.src0 }} ; SET LR5 {{ cr.src1 }} ;;
{% if upper %}
    SET LR6 {{ cr.dst64a }} ; SET LR7 {{ cr.dst64b }} ;;
{% else %}
    SET LR6 {{ cr.src0 }} ; SET LR7 {{ cr.src1 }} ;;
{% endif %}
{% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 {{ cr.planes }} ;;
plane:
    SET LR8 {{ cr.pairs }} ;;
{% if out0_d3 // 2 > 0 %}
pair:
    {{ copyrow(false) }}
    {{ copyrow(true) }}
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; DEC LR8 1 ;;
    BNE LR8 CR0 pair ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{ copyrow(false) }}
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
    DEC LR3 1 ;;
    BNE LR3 CR0 plane ;;
    HALT ;;
