{% macro product(load_next=false) %}
    MULT.RC.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if load_next %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR3 {{ cr.looplimit }} loop {% else %}; INC LR2 1 {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR2 1 ; BGE.S LR0 {{ cr.limit }} last ;;
loop:
    {{ product(true) }}
last:
    {{ product(false) }}
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
