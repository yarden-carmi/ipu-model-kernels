{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro dense_row(next_row) %}
    {{ product(cr.fp_hi, 'ADD.FIRST', cr.ds_pair ~ '.H') }} ;;
    {{ product(cr.fp_lo, 'SUB', cr.ds_pair ~ '.H') }} ;;
    {{ product(cr.nx_scale, 'ADD', cr.ds_pair ~ '.H') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1
    {% if next_row %}
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} full_loop
    {% endif %} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST', ds) }} ;;
    {{ product(cr.fp_lo, 'SUB', ds) }} ;;
    {{ product(cr.nx_scale, 'ADD', ds) }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H full ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
full:
    # Load row zero. Loads and stores see the updated LR; BLT sees the old LR.
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR1 1 ; BEQ {{ cr.total_rows }} CR1 full_last ;;
full_loop:
    {{ dense_row(true) }}
full_last:
    {{ dense_row(false) }}
    HALT ;;
