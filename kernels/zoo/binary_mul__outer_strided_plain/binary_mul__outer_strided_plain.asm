{% macro term(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro compute(ds, control='') %}
    {{ term(cr.fp_hi, 'ADD.FIRST', ds) }}
    {{ term(cr.fp_hi_base, 'SUB', ds) }}
    {{ term(cr.fp_lo, 'ADD', ds) }}
    {{ term(cr.fp_lo_base, 'SUB', ds) }}
    {{ term(cr.nx_hi, 'ADD', ds) }}
    MULT.VE LR0 {{ cr.nx_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    # The store reads LR1 after the increment in its word.
    DEC LR1 1 ; BEQ LR6 CR1 single_batch ;;
batch:
    SET LR3 CR0 ;;
channel:
    SET LR4 CR0 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR4 1 ;;
    BEQ LR4 LR6 tail ;;
    {{ compute(cr.ds_pair ~ '.H') }}
    INC LR2 1 ; INC LR3 1 ;;
    B row ;;
tail:
    {{ compute(cr.ds_pair ~ '.L') }}
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.active_rows }} channel ;;
    ADD LR2 LR2 {{ cr.skip }} ;;
    BLT.S LR1 {{ cr.last_row }} batch ;;
    HALT ;;

# With one chunk per channel, every row uses the same tail mask.
single_batch:
    SET LR3 CR1 ;;
single_row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ compute(cr.ds_pair ~ '.L', '; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.active_rows ~ ' single_row') }}
    ADD LR2 LR2 {{ cr.skip }} ;;
    BLT.S LR1 {{ cr.last_row }} single_batch ;;
    HALT ;;
