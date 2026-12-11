{# Two packed input rows supply the two halves of each output row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR2 1 ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
row:
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} {% if i == 7 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endfor %}
    SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ; SET LR6 {{ cr.idxlo }} ;;
    SET LR7 {{ cr.idxhi }} ;;
    ADDBI LRD6 64 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} {% if i == 7 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.row_step }} row ;;
    HALT ;;
