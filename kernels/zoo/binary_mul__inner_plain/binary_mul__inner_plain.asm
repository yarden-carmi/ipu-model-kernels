{% macro row(ds, next=false) %}
    MULT.VE LR0 {{ cr.k }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 {% if next %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_last }} chunk {% else %}; INC LR2 1 ; BLT.S LR2 {{ cr.group_last }} group {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR1 ; BEQ {{ cr.chunk_last }} CR0 tail ;;
chunk:
    {{ row(cr.ds80, true) }}
tail:
    {{ row(cr.tail) }}
    HALT ;;
