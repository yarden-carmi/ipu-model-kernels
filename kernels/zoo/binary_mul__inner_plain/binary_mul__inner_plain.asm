{% macro row(ds, advance, limit, target) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC {{ advance }} 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance }} {{ limit }} {{ target }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'LR2', cr.groups, 'group') }}
    HALT ;;
