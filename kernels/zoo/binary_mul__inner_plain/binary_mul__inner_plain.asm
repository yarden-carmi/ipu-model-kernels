{% macro row(ds, counter, limit, label) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC {{ counter }} 1 ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ counter }} {{ limit }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'LR2', cr.groups, 'group') }}
    HALT ;;
