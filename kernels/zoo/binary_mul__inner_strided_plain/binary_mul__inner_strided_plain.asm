{% macro row(ds, control) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; SET LR5 CR0 ;;
group:
    SET LR1 LR5 ; SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', 'INC LR3 1 ; BLT.S LR3 ' ~ cr.chunk_limit ~ ' chunk') }}
last:
    {{ row(cr.ds_pair ~ '.L', 'ADD LR5 LR5 ' ~ cr.instep ~ ' ; INC LR2 1 ; BLT.S LR2 ' ~ cr.group_limit ~ ' group') }}
    HALT ;;
