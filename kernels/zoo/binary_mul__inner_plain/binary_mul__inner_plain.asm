{% macro row(ds, control, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}
    ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense_setup ;;
partial:
    INC LR3 1 ; BEQ LR3 LR9 tail ;;
    {{ row(cr.ds_pair ~ '.H', 'INC LR2 1 ; B partial', true) }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'INC LR2 1 ; SET LR3 CR0 ; BLT.S LR2 LR8 partial', true) }}
    HALT ;;
dense_setup:
    BLT.S LR8 CR0 single ;;
dense:
    {{ row(cr.ds_pair ~ '.H', 'INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR8 dense', true) }}
single:
    {{ row(cr.ds_pair ~ '.H', 'INC LR2 1') }}
    HALT ;;
