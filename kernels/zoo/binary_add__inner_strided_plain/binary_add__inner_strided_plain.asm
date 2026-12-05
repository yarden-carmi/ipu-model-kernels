{% macro piece(piece_index) %}
    SET LR0 {{ cr.idx0 }} ; SET LR1 {{ cr.idx1 }} ; LD.MULT R0 LR8 {{ cr.in0 }} {% if piece_index %}; ADDBI LRD2 8{% endif %} ;;
    {% for i in range(4) %}
    MULT.VE LR6 CR1 0 LR6 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if i %}; ADDBI LRD0 8 ; ADDBI LRD2 8{% endif %} {% if i == 3 %}; INC LR8 1{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
loop:
    SET LR2 {{ cr.idx0 }} ; SET LR3 {{ cr.idx1 }} ;;
    {% for i in range(4) %}{{ piece(i) }}{% endfor %}
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR6 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR6 CR1 0 LR6 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR6 CR1 0 LR6 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; BLT.S LR9 {{ cr.limit }} next ;;
    HALT ;;
next:
    INC LR9 1 ; B loop ;;
