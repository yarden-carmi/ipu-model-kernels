{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    {{ product(cr.fp_base, 'SUB', ds) }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro copyrow(ds, control, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if prefetch %}; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}
    ; {{ control }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.full_lanes }} CR0 identity_dispatch ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
    BNE {{ cr.chunks }} CR1 fast_setup ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 partial_stream_setup ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
fast_setup:
    SET LR4 CR0 ; DEC LR1 1 ; SET LR5 {{ cr.chunks }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR5 1 ;;
fast_group:
    SET LR3 CR1 ;;
fast_chunk:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR3 LR5 fast_chunk ;;
    BEQ LR4 {{ cr.groups_last }} fast_final ;;
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR4 {{ cr.groups }} fast_group ;;
fast_final:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; HALT ;;
partial_stream_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} partial_single ;;
    DEC LR1 1 ;;
partial_stream:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} partial_stream ;;
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
partial_single:
    {{ row(cr.ds_pair ~ '.L') }}
    HALT ;;
identity_dispatch:
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BNE {{ cr.chunks }} CR1 identity_long_loop ;;
identity_short_loop:
    {% for i in range(15) %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR3 16 ; BLT.S LR3 ' ~ cr.full_lanes ~ ' identity_short_loop', true) }}
    {% for i in range(15) %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; HALT') }}
identity_long_loop:
    {% for i in range(11) %}
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_lanes ~ ' identity_long_loop', true) }}
    {% for i in range(11) %}
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; HALT') }}
dense:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ LR1 {{ cr.last_row }} dense_single ;;
    DEC LR1 1 ;;
dense_loop:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
dense_last:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
dense_single:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    {{ product(cr.fp_base, 'SUB', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
