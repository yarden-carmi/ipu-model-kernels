{% macro row(ds, coefficient) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.full_lanes }} CR0 identity_group ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
    INC LR3 1 ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', cr.nx_scale) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L', cr.nx_scale) }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR14 group ;;
    HALT ;;
identity_group:
    {{ row(cr.ds_pair ~ '.L', 'CR1') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR14 identity_group ;;
    HALT ;;
