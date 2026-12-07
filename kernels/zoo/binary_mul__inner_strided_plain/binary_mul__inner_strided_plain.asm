{% macro row(idx, last=false) %}
    MULT.RC.VE {{ idx }} {{ cr.top }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE {{ idx }} {{ cr.base }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if last %}; ADD LR1 LR1 {{ cr.stride }} ; INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR5 128 ; INC LR6 48 ; INC LR7 96 ;;
    SET LR8 CR0 ;;
    INC LR8 144 ;;
group:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR9 LR1 ;;
    INC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR5 ;;
    {{ row('LR0') }}
    {{ row('LR6') }}
    {{ row('LR7') }}
    {{ row('LR8', true) }}
    HALT ;;
