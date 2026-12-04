{% macro row(ds, next_word) %}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {{ next_word }} ;;
{% endmacro %}
{% set full = cr.ds_pair ~ '.H' %}
{% set partial = cr.ds_pair ~ '.L' %}
# Loads and stores use updated offsets; branches compare pre-update counters.
{% set advance = '; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 ' ~ cr.in0 %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR1 1 ; BEQ {{ cr.full_chunks }} {{ cr.two }} triple ;;
    BEQ {{ cr.last }} {{ cr.full_lanes }} dense ;;
    SET LR4 CR0 ;;
group:
    SET LR3 CR1 ; BEQ LR0 {{ cr.full_chunks }} tail ;;
chunk:
    {{ row(full, advance ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_chunks ~ ' chunk') }}
tail:
    {{ row(partial, '; INC LR1 1 ; BEQ LR4 ' ~ cr.last_group ~ ' done') }}
    INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR0 LR0 group ;;

dense:
    BEQ LR2 {{ cr.last_row }} dense_last ;;
dense_loop:
    {{ row(full, advance ~ ' ; BLT.S LR2 ' ~ cr.penultimate ~ ' dense_loop') }}
dense_last:
    {{ row(full, '; INC LR1 1') }}
    HALT ;;

# Two full chunks and one tail: pipeline the load across group boundaries.
triple:
    {{ row(full, advance) }}
    {{ row(full, advance ~ ' ; BEQ LR2 ' ~ cr.penultimate ~ ' triple_last') }}
    {{ row(partial, advance ~ ' ; BEQ LR0 LR0 triple') }}
triple_last:
    {{ row(partial, '; INC LR1 1') }}
done:
    HALT ;;
