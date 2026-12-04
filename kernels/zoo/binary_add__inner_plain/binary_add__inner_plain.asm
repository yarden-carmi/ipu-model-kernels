{% macro add(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.width }} ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ LR6 CR1 tail ;;
    {{ add('CR15.L') }}
    INC LR5 1 ; DEC LR6 1 ; B row ;;
tail:
    {{ add(cr.tail ~ '.L') }}
    INC LR5 1 ; SET LR6 {{ cr.width }} ;;
    BLT.S LR5 {{ cr.rows }} row ;;
    HALT ;;
