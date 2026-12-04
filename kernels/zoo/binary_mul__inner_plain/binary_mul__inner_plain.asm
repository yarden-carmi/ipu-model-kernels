{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds, next_word) %}
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    {{ product(cr.fp_base, 'SUB', ds) }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {{ next_word }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BEQ {{ cr.last }} {{ cr.full_lanes }} dense ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
    # LR2 points to the loaded row; LR1 advances to it in the store word.
group:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR1 ;;
    BEQ LR0 {{ cr.full_chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_chunks ~ ' chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', '; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 ' ~ cr.last_group ~ ' group') }}
    HALT ;;
dense:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ LR1 {{ cr.last_row }} dense_single ;;
    DEC LR1 1 ;;
dense_loop:
    {{ row(cr.ds_pair ~ '.H', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 ' ~ cr.penultimate ~ ' dense_loop') }}
dense_last:
    {{ row(cr.ds_pair ~ '.H', '; INC LR1 1') }}
    HALT ;;
dense_single:
    {{ row(cr.ds_pair ~ '.H', '') }}
    HALT ;;
