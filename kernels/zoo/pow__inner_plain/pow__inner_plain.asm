{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 {{ cr.groups }} ;;
group:
    SET LR4 {{ cr.full_chunks }} ; BEQ {{ cr.full_chunks }} CR0 last_chunk ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    DEC LR4 1 ; BNE LR4 CR1 chunk ;;
last_chunk:
    {{ row(cr.ds_pair ~ '.L') }}
    DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
