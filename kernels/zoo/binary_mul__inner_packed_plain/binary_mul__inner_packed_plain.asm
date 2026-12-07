{% macro row(ds, control) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; {{ control }} ;;
{% endmacro %}
{% set prefetch = 'LD.MULT.CYCLIC LR2 ' ~ cr.in0 ~ ' LR0 ; INC LR1 1 ; INC LR2 1' %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ; BEQ LR0 {{ cr.last }} last ;;
    BEQ {{ cr.chunks }} CR1 stream ;;
    BEQ {{ cr.ds_full }} {{ cr.ds_tail }} stream ;;
    SET LR3 {{ cr.full_end }} ;;
full_rows:
    {{ row(cr.ds_full, prefetch ~ ' ; BLT.S LR2 LR3 full_rows') }}
    BEQ LR2 {{ cr.last }} last ;;
    {{ row(cr.ds_tail, prefetch ~ ' ; ADD LR3 LR3 ' ~ cr.chunks ~ ' ; BEQ LR0 CR0 full_rows') }}
stream:
    {{ row(cr.ds_tail, prefetch ~ ' ; BLT.S LR2 ' ~ cr.penultimate ~ ' stream') }}
last:
    {{ row(cr.ds_tail, 'INC LR1 1') }}
    HALT ;;
