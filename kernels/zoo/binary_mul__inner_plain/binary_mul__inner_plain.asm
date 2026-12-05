{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds, control) %}
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    {{ product(cr.fp_base, 'SUB', ds) }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ; SET LR3 CR0 ; BEQ {{ cr.chunks }} CR1 single ;;
group:
    {{ row(cr.ds_pair ~ '.H', 'INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.chunks_m2 ~ ' group') }}
    {{ row(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ; BLT.S LR2 ' ~ cr.last_row ~ ' group') }}
    HALT ;;
single:
    {{ row(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR2 1 ; BLT.S LR2 ' ~ cr.last_row ~ ' single') }}
    HALT ;;
